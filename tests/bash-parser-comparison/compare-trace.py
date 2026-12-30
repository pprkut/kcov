#!/usr/bin/env python3
"""Compare the bash parsers with the lines bash reports when executing scripts.

Usage: compare-trace.py [--bash <bash>] <setup.sh output directory> <script>...

This EXECUTES the scripts, so only use it with ones you trust. It works with
any bash since 4.2, and includes the commands in $(...). Lines which are not
executed are listed as "false", so use scripts which execute all commands, like
the ones in tests/bash/syntax (the branch with the mvdan.cc/sh based parser has
more of them).
"""

import argparse
import os
import subprocess
import tempfile

PARSERS = ("mvdan", "tree-sitter", "legacy")


def reported_lines(bash, path):
    with tempfile.NamedTemporaryFile() as trace:
        subprocess.run(
            [bash, "-c", 'exec 7>"$2"; BASH_XTRACEFD=7; '
             "PS4='@TRACE@${LINENO}@${BASH_SOURCE}@'; set -x; . \"$1\"", "trace", path, trace.name],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
        data = trace.read().decode("utf-8", "replace")
    entries = [entry.split("@") for entry in data.split("@TRACE@")[1:]]

    return {int(e[0]) for e in entries if len(e) > 1 and e[0].isdigit() and e[1] == path}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    parser.add_argument("--bash", default="bash")
    parser.add_argument("tools")
    parser.add_argument("scripts", nargs="+")
    args = parser.parse_args()

    version = subprocess.run([args.bash, "-c", "echo $((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1]))"],
                             capture_output=True, text=True, check=True).stdout.strip()
    for script in args.scripts:
        path = os.path.abspath(script)
        reported = reported_lines(args.bash, path)
        for name in PARSERS:
            out = subprocess.run([f"{args.tools}/{name}", version, path], capture_output=True, text=True).stdout
            lines = {int(line) for line in out.split("\n") if line.isdigit()}
            print(f"bash {version} {name:12} {os.path.basename(path):24} {len(reported):4} lines,"
                  f" lost: {sorted(reported - lines)}, false: {sorted(lines - reported)}")


if __name__ == "__main__":
    main()
