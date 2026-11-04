"""Check the lines kcov considers code in bash scripts against bash itself.

Each script in tests/bash/syntax executes all of its commands. The lines bash
reports for them (via $LINENO in an xtrace) must be exactly the lines kcov
reports as code: a line bash reports but kcov doesn't know loses coverage, and
a line kcov knows but bash never reports shows up as uncovered.

Set KCOV_TEST_BASH to run the scripts with another bash than the one in PATH.
"""

import os
import subprocess
import tempfile
import xml.dom.minidom

import libkcov


def bash_command():
    return os.environ.get("KCOV_TEST_BASH", "bash")


_have_syntax_parser = None


class BashSyntaxBase(libkcov.TestCase):
    def haveSyntaxParser(self):
        """Was kcov built with tree-sitter? The built-in parser fails these tests"""
        global _have_syntax_parser

        if _have_syntax_parser is None:
            rv, output = self.doCmd(
                self.kcov
                + " --debug=2 --bash-dont-parse-binary-dir "
                + self.outbase
                + "/kcov/probe "
                + self.sources
                + "/tests/bash/short-test.sh"
            )
            _have_syntax_parser = b"bash_code_line" in output

        return _have_syntax_parser

    def reportedLines(self, path):
        """The lines bash reports while executing the script"""
        with tempfile.NamedTemporaryFile() as trace:
            subprocess.run(
                [
                    bash_command(),
                    "-c",
                    'exec 7>"$2"; BASH_XTRACEFD=7; '
                    "PS4='kcov-ref@${BASH_SOURCE}@${LINENO}@'; set -x; "
                    '. "$1"',
                    "kcov-reference",
                    path,
                    trace.name,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                cwd=os.path.dirname(path),
                timeout=60,
            )
            data = trace.read().decode("utf-8", "replace")

        lines = set()
        for entry in data.split("kcov-ref@")[1:]:
            parts = entry.split("@")
            if len(parts) >= 2 and parts[0] == path and parts[1].isdigit():
                lines.add(int(parts[1]))

        return lines

    def kcovLines(self, path):
        """Line -> hits for the script, as reported by kcov"""
        name = os.path.basename(path)
        rv, output = self.do(
            self.kcov
            + " --bash-parser="
            + bash_command()
            + " --bash-dont-parse-binary-dir "
            + self.outbase
            + "/kcov "
            + path
        )
        self.assertEqual(0, rv, output)

        dom = xml.dom.minidom.parse(self.outbase + "/kcov/" + name + "/cobertura.xml")
        for cls in dom.getElementsByTagName("class"):
            if os.path.basename(cls.getAttribute("filename")) == name:
                return {
                    int(line.getAttribute("number")): int(line.getAttribute("hits"))
                    for line in cls.getElementsByTagName("line")
                }

        self.fail("%s not in the kcov report" % name)

    def checkScript(self, script):
        if not self.haveSyntaxParser():
            self.skipTest("kcov was built without tree-sitter")

        path = os.path.abspath(self.sources + "/tests/bash/syntax/" + script)

        reported = self.reportedLines(path)
        self.assertTrue(reported, "bash reported no lines for " + path)

        lines = self.kcovLines(path)
        code = set(lines.keys())
        covered = {line for line, hits in lines.items() if hits > 0}

        self.assertEqual(
            [], sorted(reported - code), "lines bash reports, but kcov doesn't consider code"
        )
        self.assertEqual(
            [], sorted(code - reported), "lines kcov considers code, but bash never reports"
        )
        self.assertEqual(sorted(reported), sorted(covered))


class bash_syntax_simple_commands(BashSyntaxBase):
    def runTest(self):
        self.checkScript("simple-commands.sh")


class bash_syntax_compound_commands(BashSyntaxBase):
    def runTest(self):
        self.checkScript("compound-commands.sh")


class bash_syntax_substitutions(BashSyntaxBase):
    def runTest(self):
        self.checkScript("substitutions.sh")
