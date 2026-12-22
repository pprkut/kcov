// Prints the lines kcov's tree-sitter based parser considers code, with the
// same interface as the helper of the mvdan.cc/sh based one:
//
//   tree-sitter-lines <bash version, e.g., 502> <script>
#include <bash-syntax-parser.hh>

#include <cstdlib>
#include <fstream>
#include <iostream>
#include <sstream>

int main(int argc, char **argv)
{
	if (argc != 3)
	{
		std::cerr << "Usage: tree-sitter-lines <bash version> <script>\n";
		return 2;
	}

	std::stringstream source;
	std::vector<unsigned int> lines;

	source << std::ifstream(argv[2]).rdbuf();
	if (!kcov::bash::findCodeLines(source.str(), atoi(argv[1]), lines))
		std::cout << "error 1 can't be parsed\n";
	for (unsigned int line : lines)
		std::cout << line << "\n";

	return 0;
}
