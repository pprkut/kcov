#!/usr/bin/env bash
# Build what's needed to compare the bash parsers, see README.md.
#
# Usage: setup.sh <output directory> [<mvdan.cc/sh version>]
#
# The second argument is a git revision with the parser based on mvdan.cc/sh, or
# a directory with its source. BASH_TARBALL can be set to a local copy of the
# bash 5.2.37 source.
set -euo pipefail

if [ $# -lt 1 ]; then
  sed -n '2,8s/^# \{0,1\}//p' "$0" >&2
  exit 1
fi

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
mvdan=${2:-origin/bash-parser-mvdan-sh}
work="$out/work"
rm -rf "$work"
mkdir -p "$work"

# Insert a line after another one, which must be there exactly once
insert_after() {
  local file="$1" after="$2" line="$3"

  if [ "$(grep -cxF -- "$after" "$file")" != 1 ]; then
    echo "$file changed, please adjust $0: $after" >&2
    exit 1
  fi
  awk -v after="$after" -v line="$line" '{ print } $0 == after { print line }' "$file" > "$file.new"
  mv "$file.new" "$file"
}

echo "== bash which prints the lines of commands with -n"
tarball=${BASH_TARBALL:-}
if [ -z "$tarball" ]; then
  tarball="$work/bash.tar.gz"
  curl -fsSL -o "$tarball" https://ftp.gnu.org/gnu/bash/bash-5.2.37.tar.gz
fi
mkdir "$work/bash"
tar xf "$tarball" -C "$work/bash" --strip-components=1
patch -s -d "$work/bash" -p1 < "$here/bash-5.2-dump-lines.patch"
(
  cd "$work/bash"
  # gnu17, as it doesn't build with C23, the default of recent compilers
  ./configure --without-bash-malloc --disable-nls CFLAGS="-O2 -w -std=gnu17"
  make -j"$(nproc)"
) > "$work/bash.log" 2>&1 || { tail "$work/bash.log" >&2; exit 1; }
cp "$work/bash/bash" "$out/bash-lines"

echo "== tree-sitter based parser"
cmake -S "$root" -B "$work/kcov" -DKCOV_TREE_SITTER=BUNDLED > "$work/kcov.log"
make -C "$work/kcov" -j"$(nproc)" kcov_tree_sitter kcov_tree_sitter_bash >> "$work/kcov.log" 2>&1
include=$(sed -n 's/^-- Using bundled tree-sitter from \(.*\) and tree-sitter-bash from .*/\1/p' "$work/kcov.log")
build_tree_sitter() {
  "${CXX:-c++}" -std=c++17 -O2 -I"$root/src/engines" -I"$include/lib/include" -o "$1" \
    "$here/tree-sitter-lines.cc" "$2" \
    "$work/kcov/src/libkcov_tree_sitter_bash.a" "$work/kcov/src/libkcov_tree_sitter.a"
}
build_tree_sitter "$out/tree-sitter" "$root/src/engines/bash-syntax-parser.cc"
# Without the commands in substitutions, as bash -n doesn't know them either
awk '
  { print }
  /^\t\tvoid visit\(TSNode node, const Context &ctx, const char \*parentType\)$/ { getline; print; \
    print "\t\t\tif (isOneOf(node, { \"command_substitution\", \"process_substitution\" })) return;"; done = 1 }
  END { exit !done }
' "$root/src/engines/bash-syntax-parser.cc" > "$work/no-substitutions.cc"
build_tree_sitter "$out/tree-sitter-no-substitutions" "$work/no-substitutions.cc"

echo "== line-based parser"
# The code between two lines (without the last one), which must be there
extract() {
  awk -v from="$2" -v to="$3" '
    index($0, from) == 1 { found = 1 }
    found && index($0, to) == 1 { done = 1; exit }
    found { print }
    END { exit !done }
  ' "$1" || { echo "$1 changed, please adjust $0: $2" >&2; exit 1; }
}
extract "$root/src/engines/bash-engine.cc" $'\tsize_t findHeredocStart(' $'\tpid_t m_child;' > "$work/legacy-parser.inc"
extract "$root/src/utils.cc" 'std::string trim_string(' '// Cache for ::realpath' > "$work/trim-string.inc"
"${CXX:-c++}" -std=c++17 -O2 -I"$work" -I"$root/src/include" -o "$out/legacy" "$here/legacy-lines.cc"

echo "== mvdan.cc/sh based parser"
if [ -d "$mvdan" ]; then
  cp -r "$mvdan" "$work/mvdan"
else
  git -C "$root" archive "$mvdan" src/engines/bash-line-parser | tar x -C "$work"
  mv "$work/src/engines/bash-line-parser" "$work/mvdan"
fi
(cd "$work/mvdan" && CGO_ENABLED=0 GOTOOLCHAIN=auto go build -buildvcs=false -o "$out/mvdan" .)
insert_after "$work/mvdan/lines.go" 'func (f *finder) visitWords(node syntax.Node, ctx context) {' \
  '	if f != nil { return }'
(cd "$work/mvdan" && CGO_ENABLED=0 GOTOOLCHAIN=auto go build -buildvcs=false -o "$out/mvdan-no-substitutions" .)

rm -rf "$work"
echo "Done: $out"
