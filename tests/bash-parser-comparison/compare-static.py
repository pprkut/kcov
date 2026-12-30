#!/usr/bin/env python3
"""Compare the bash parsers with bash, for all scripts in some directories.

Usage: compare-static.py [--json <file>] <setup.sh output directory> <directory>...

Nothing is executed: a patched bash prints the lines it assigns to the commands
when it only parses the scripts (bash -n). As it doesn't look into $(...) then,
the commands in these are left out. compare-trace.py includes them. "legacy" is
the line-based parser of kcov.

"lost" are lines of commands a parser doesn't know, for which coverage is lost.
"false" are lines it takes as commands, but bash doesn't, which would always be
reported as uncovered. "failed" are scripts a parser exited with an error for.
"""

import argparse
import collections
import concurrent.futures
import hashlib
import json
import os
import subprocess

PARSERS = ("mvdan", "tree-sitter", "legacy")
SHELLS = (b"sh", b"bash", b"dash", b"ksh")
EXTENSIONS = (".sh", ".bash", ".SlackBuild", ".tests", ".sub")


def is_script(path):
    if os.path.islink(path) or not os.path.isfile(path) or os.path.getsize(path) > 3000000:
        return None
    with open(path, "rb") as f:
        data = f.read()
    if b"\0" in data:
        return None
    first = data.split(b"\n", 1)[0]
    if first.startswith(b"#!"):
        words = first[2:].split()
        if words and os.path.basename(words[0]) == b"env":
            words = words[1:]
        if not words or os.path.basename(words[0]) not in SHELLS:
            return None
    elif not path.endswith(EXTENSIONS):
        return None

    return hashlib.sha1(data).digest()


def find_scripts(directories):
    scripts = {}
    for directory in directories:
        for base, dirs, files in os.walk(directory):
            if ".git" in dirs:
                dirs.remove(".git")
            for name in files:
                path = os.path.join(base, name)
                digest = is_script(path)
                if digest:
                    scripts.setdefault(digest, path)
    return list(scripts.values())


def run(command):
    """The lines a program prints, or None if it fails"""
    try:
        result = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True, timeout=60)
    except subprocess.TimeoutExpired:
        return None
    if result.returncode != 0:
        return None
    return {int(line) for line in result.stdout.split(b"\n") if line.isdigit()}


def compare(tools, path):
    # extglob, as scripts can enable it before they use it
    expected = run([f"{tools}/bash-lines", "-O", "extglob", "-n", path])
    if expected is None:
        return path, None, {}
    found = {p: run([f"{tools}/{p}-no-substitutions", "502", path]) for p in PARSERS if p != "legacy"}
    found["legacy"] = run([f"{tools}/legacy", "502", path])
    # It doesn't know what a substitution is, so ignore the lines with commands in these
    if found["legacy"] is not None:
        found["legacy"] -= (run([f"{tools}/mvdan", "502", path]) or set()) - expected
    return path, expected, found


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    parser.add_argument("--json", help="write the files with differences to this file")
    parser.add_argument("tools")
    parser.add_argument("directories", nargs="+")
    args = parser.parse_args()

    scripts = find_scripts(args.directories)
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        results = list(pool.map(lambda path: compare(args.tools, path), scripts))

    totals = {p: collections.Counter() for p in PARSERS}
    details = {p: {} for p in PARSERS}
    compared = [r for r in results if r[1] is not None]
    for path, expected, found in compared:
        for name, lines in found.items():
            if lines is None:
                totals[name]["failed"] += 1
                lines = set()
            lost, false = sorted(expected - lines), sorted(lines - expected)
            if lost or false:
                totals[name].update({"files": 1, "lost": len(lost), "false": len(false)})
                details[name][path] = {"lost": lost, "false": false}

    print(f"{len(compared)} scripts with {sum(len(r[1]) for r in compared)} lines"
          f" ({len(results) - len(compared)} more which bash can't parse)")
    print(f"{'':12} {'wrong files':>12} {'lost lines':>12} {'false lines':>12} {'failed':>8}")
    for name, t in totals.items():
        print(f"{name:12} {t['files']:12} {t['lost']:12} {t['false']:12} {t['failed']:8}")

    if args.json:
        with open(args.json, "w") as f:
            json.dump(details, f, indent=1)


if __name__ == "__main__":
    main()
