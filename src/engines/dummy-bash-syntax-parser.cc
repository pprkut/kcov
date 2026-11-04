#include "bash-syntax-parser.hh"

// Used when kcov is built without tree-sitter. The bash engine then falls
// back to its built-in line-based parser.

bool kcov::bash::syntaxParserAvailable()
{
	return false;
}

bool kcov::bash::findCodeLines(const std::string &source, unsigned int bashVersion,
		std::vector<unsigned int> &lines)
{
	(void) source;
	(void) bashVersion;
	(void) lines;

	return false;
}
