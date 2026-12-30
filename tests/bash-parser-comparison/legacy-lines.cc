// Prints the lines kcov's line-based bash parser considers code, with the same
// interface as the helper of the mvdan.cc/sh based one:
//
//   legacy-lines <bash version, e.g., 502> <script>
//
// The version is ignored, as this parser doesn't distinguish them.
//
// setup.sh takes the code of the parser from src/engines/bash-engine.cc.
#include <utils.hh>

#include <cctype>
#include <cstdio>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>

#undef kcov_debug
#define kcov_debug(...) do { } while (0)

#include "trim-string.inc"

class LegacyParser
{
public:
	void fileLineFound(uint32_t crc, const std::string &filename, unsigned int lineNo)
	{
		std::cout << lineNo << "\n";
	}

#include "legacy-parser.inc"
};

int main(int argc, char **argv)
{
	if (argc != 3)
	{
		std::cerr << "Usage: legacy-lines <bash version> <script>\n";
		return 2;
	}

	std::ifstream file(argv[2]);
	std::vector<std::string> lines;
	std::string line;

	while (std::getline(file, line))
		lines.push_back(line);
	LegacyParser().parseFileFull(argv[2], lines, 0);

	return 0;
}
