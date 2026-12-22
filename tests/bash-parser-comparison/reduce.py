#!/usr/bin/env python3
"""Shrink a script to a small one which a parser still gets wrong.

Usage: reduce.py <setup.sh output directory> <mvdan|tree-sitter> <script>...

Removes lines as long as bash can parse the script and the parser loses a line.
Nothing is executed.
"""

import subprocess
import sys
import tempfile


def lines_of(command):
    result = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True)

    return result.returncode, {int(x) for x in result.stdout.split(b"\n") if x.isdigit()}


def is_wrong(tools, parser, lines):
    with tempfile.NamedTemporaryFile(suffix=".sh") as f:
        f.write(b"\n".join(lines) + b"\n")
        f.flush()
        status, expected = lines_of([f"{tools}/bash-lines", "-O", "extglob", "-n", f.name])

        return status == 0 and bool(expected - lines_of([f"{tools}/{parser}-no-substitutions", "502", f.name])[1])


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    tools, parser = sys.argv[1:3]
    for path in sys.argv[3:]:
        with open(path, "rb") as f:
            lines = f.read().rstrip(b"\n").split(b"\n")
        if not is_wrong(tools, parser, lines):
            print(f"### {path}: no lines are lost")
            continue
        size = max(len(lines) // 2, 1)
        while size:
            i = 0
            while i < len(lines):
                shorter = lines[:i] + lines[i + size:]
                if shorter and is_wrong(tools, parser, shorter):
                    lines = shorter
                else:
                    i += size
            size //= 2
        print(f"### {path}")
        print(b"\n".join(lines).decode("utf-8", "replace"))


if __name__ == "__main__":
    main()
