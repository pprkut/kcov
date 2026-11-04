#pragma once

#include <string>
#include <vector>

namespace kcov
{
	namespace bash
	{
		/**
		 * Check if kcov was built with the tree-sitter based bash parser.
		 */
		bool syntaxParserAvailable();

		/**
		 * Find the lines of a bash script where bash reports executed commands.
		 *
		 * Bash reports the line of a command through $LINENO, which kcov uses
		 * for both the PS4 and the DEBUG trap methods. The line is not always
		 * the first line of the command (e.g., for multi-line strings it is
		 * the last), and inside command substitutions it also depends on the
		 * bash version. The returned lines are the ones bash will report.
		 *
		 * @param source the contents of the script
		 * @param bashVersion the bash version as major * 100 + minor, e.g., 502
		 *        for bash 5.2
		 * @param lines output: the line numbers (1-based), sorted and unique
		 *
		 * @return true if the script could be parsed, false if the parser is
		 *         unavailable or failed, in which case @a lines is untouched
		 */
		bool findCodeLines(const std::string &source, unsigned int bashVersion,
				std::vector<unsigned int> &lines);
	}
}
