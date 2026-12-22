# Comparing bash parsers

There are two alternatives for kcov's line-based bash parser: one based on
[tree-sitter-bash](https://github.com/tree-sitter/tree-sitter-bash) (this
branch), and one based on [mvdan.cc/sh](https://github.com/mvdan/sh) (branch
`claude/bash-parser-mvdan-sh`). These tools compare both with bash itself.

## Setup

```sh
./setup.sh /path/to/tools
```

This builds both parsers and a patched bash. It needs what's needed to build
kcov and bash, Go, and network access. By default, the mvdan.cc/sh based parser
is taken from `origin/claude/bash-parser-mvdan-sh`; pass another revision, or a
directory with its source, as the second argument.

## Tools

* `compare-static.py /path/to/tools <directory>...` checks all shell scripts in
  some directories without executing them. For that, bash is patched to print
  the lines it assigns to commands with `bash -n`. As bash doesn't look into
  `$(...)` then, the commands in these are left out.
* `compare-trace.py /path/to/tools <script>...` **executes** scripts, and compares
  with the lines bash reports. It includes `$(...)`, and works with any bash
  since 4.2 (`--bash`), as the lines differ between versions.
* `reduce.py /path/to/tools <parser> <script>...` shrinks a script to a small
  one which the parser still gets wrong, e.g., for a bug report.

## Results

From December 2026, with tree-sitter-bash 0.25.1 and mvdan.cc/sh 3.15.0. "Lost"
lines have commands the parser doesn't know, "false" ones have none according to
bash.

| Scripts | Lines | | Wrong files | Lost lines | False lines |
|---|---|---|---|---|---|
| 1: 15168 | 698930 | mvdan.cc/sh | 0 | 0 | 0 |
| | | tree-sitter | 671 | 6127 | 644 |
| 2: 9227 | 307262 | mvdan.cc/sh | 6 | 7 | 10 |
| | | tree-sitter | 190 | 9838 | 461 |
| 3: 7298 | 351975 | mvdan.cc/sh | 3 | 3 | 7 |
| | | tree-sitter | 263 | 11658 | 133 |

Problems found with the first two sets were fixed before getting these numbers.
The third set wasn't used before, so it's the best indication of how the parsers
do with other scripts. (With the fixes for it, mvdan.cc/sh has 1 false line.)

The scripts are from (the latest revisions at that time of) these repositories
on GitHub:

1. SlackBuildsOrg/slackbuilds, scop/bash-completion, bats-core/bats-core,
   ohmybash/oh-my-bash, acmesh-official/acme.sh, dylanaraps/neofetch,
   dehydrated-io/dehydrated, pi-hole/pi-hole, nvm-sh/nvm, rbenv/ruby-build,
   pyenv/pyenv, asdf-vm/asdf, git/git, docker-library/official-images,
   drwetter/testssl.sh, tj/git-extras, Bash-it/bash-it, dracutdevs/dracut,
   koalaman/shellcheck
2. LibreELEC/LibreELEC.tv, RetroPie/RetroPie-Setup, alebcay/awesome-shell,
   rcaloras/bash-preexec, basherpm/basher, DannyBen/bashly, akinomyoga/ble.sh,
   bpkg/bpkg, v2fly/fhs-install-v2ray, ko1nksm/getoptions, gitwatch/gitwatch,
   Homebrew/install, jenv/jenv, kubernetes/kubernetes, pprkut/lintpkg,
   bashup/mdsh, moby/moby, scopatz/nanorc, gentoo/netifrc, openrc/openrc,
   angristan/openvpn-install, pivpn/pivpn, rvm/rvm, shellspec/shellspec,
   kward/shunit2, termux/termux-packages, tmux-plugins/tpm, openzfs/zfs,
   and the tests of bash 5.2.37
3. FFmpeg/FFmpeg, GameServerManagers/LinuxGSM, community-scripts/ProxmoxVE,
   ansible/ansible, sstephenson/bats, armbian/build, cloudflare/cfssl,
   containerd/containerd, bitnami/containers, python/cpython,
   89luca89/distrobox, docker-mailserver/docker-mailserver, dokku/dokku,
   grpc/grpc, CISOfy/lynis, tj/n, nodejs/node-gyp, openwrt/openwrt,
   postgres/postgres, rear/rear, sbopkg/sbopkg, spack/spack, apache/spark,
   systemd/systemd, void-linux/void-packages, webinstall/webi-installers

The errors of the tree-sitter parser are mostly not the constructs which can't be
parsed, but the commands after them: to recover, tree-sitter often takes these as
arguments of an earlier command. That's not always marked as an error in the
syntax tree, so kcov can't detect it. An example is

```sh
: a
\. ./b
```
