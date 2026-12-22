#!/usr/bin/env bash
# Every command in this file is executed. The bash_syntax tests check that
# the lines kcov considers code are exactly the lines bash reports.
#
# Cases found by comparing with the line numbers bash itself assigns to the
# commands of about 25000 scripts.

# With nested for ((, bash reports all on the line of the last one
for ((i = 0; i < 1; i++)); do
  echo outer
  for ((j = 0; j < 1; j++)); do
    echo inner
  done
done
for ((i = 0; i < 1; i++)); do
  x=$(for ((j = 0; j < 1; j++)); do
    echo inner
  done)
done
for \
  ((i = 0; i < 1; i++)); do echo; done

# The token after "sort" is a newline, which makes bash read the heredoc
cat <<EOF | sort
one
two
EOF
cat <<EOF | cat # comment
one
EOF

# Backslash-newlines directly after a word belong to it
y="a"\
"b"
echo\
 joined
export\
 z=1
for i\
  in 1; do echo; done
