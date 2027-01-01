#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Builds the image from the assembled tree with the build-docker.sh of
# pi-gen, which runs the build in a privileged container, then moves what
# it made out of the tree.

set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

usage() {
  cat <<EOF
Usage: build-image.sh [options]

Runs build-docker.sh in the tree assembled by build-tree.sh, with the
configuration of the tree, then moves the image and the build logs from
the deploy directory of the tree to the output directory.

build-docker.sh builds a container image from the tree and runs the build
in a privileged container named pigen_work, which it removes when the
build succeeds. It calls sudo by itself when the container engine cannot
be used by this user or runs rootless. A container left by a failed build
stops the next one: remove it, or pass --continue.

Options:
  --tree DIR             The assembled tree (default: build/pi-gen of the
                         repository, or \$TREE_DIR).
  --out-dir DIR          Where the image is moved (default: out of the
                         repository, or \$OUT_DIR).
  --docker COMMAND       The container engine (default: docker, or \$DOCKER).
  --continue             Go on in the container left by a failed build,
                         from the tree as it is now.
  --keep-container       Keep the container after a build that succeeds.
  --dry-run              Print the command without running it.
  -h, --help             Print this help.
  --version              Print the version.
EOF
}

tree_dir=${TREE_DIR:-$ROOT_DIR/build/pi-gen}
out_dir=${OUT_DIR:-$ROOT_DIR/out}
docker=${DOCKER:-docker}
continue_build=0
keep_container=0
dry_run=0

while [ $# -gt 0 ]; do
  case "$1" in
    --tree) tree_dir=$(option_value "$1" $# "${2:-}"); shift ;;
    --out-dir) out_dir=$(option_value "$1" $# "${2:-}"); shift ;;
    --docker) docker=$(option_value "$1" $# "${2:-}"); shift ;;
    --continue) continue_build=1 ;;
    --keep-container) keep_container=1 ;;
    --dry-run) dry_run=1 ;;
    -h | --help) usage; exit 0 ;;
    --version) echo "build-image.sh (mypi) $MYPI_VERSION"; exit 0 ;;
    *) usage_error "unknown argument: $1" ;;
  esac
  shift
done

{ [ -f "$tree_dir/.mypi-tree" ] && [ -f "$tree_dir/config" ]; } ||
  die "no assembled tree in $tree_dir: run build-tree.sh first"
tree_dir=$(cd "$tree_dir" && pwd)
# The tree has no git history: pi-gen is told the commit it was copied from.
commit=$(cat "$tree_dir/.mypi-tree")

command=(env "GIT_HASH=$commit" "DOCKER=$docker")
[ "$continue_build" -eq 0 ] || command+=(CONTINUE=1)
[ "$keep_container" -eq 0 ] || command+=(PRESERVE_CONTAINER=1)
command+=(./build-docker.sh -c "$tree_dir/config")

if [ "$dry_run" -eq 1 ]; then
  printf 'cd %q &&' "$tree_dir"
  printf ' %q' "${command[@]}"
  printf '\n'
  exit 0
fi

command -v "$docker" > /dev/null || die "$docker not found: install it or name the container engine with --docker"

# What an earlier build left in the tree is not part of this one.
rm -rf "$tree_dir/deploy"
(cd "$tree_dir" && "${command[@]}") || die "build-docker.sh failed (tree: $tree_dir)"

[ -d "$tree_dir/deploy" ] && [ -n "$(ls -A "$tree_dir/deploy")" ] ||
  die "build-docker.sh left nothing in $tree_dir/deploy"
mkdir -p "$out_dir"
cp -a "$tree_dir/deploy/." "$out_dir/"
rm -rf "$tree_dir/deploy"

image=$(find "$out_dir" -maxdepth 1 -name '*.img*' -printf '%T@ %p\n' | sort -n | tail -n 1 | cut -d' ' -f2-)
echo "==> image: ${image:-none found in $out_dir}"
