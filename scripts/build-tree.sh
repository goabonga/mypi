#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Assembles the tree pi-gen builds the image from: a copy of the pi-gen
# checked out by fetch-pi-gen.sh, the stage of this repository and the
# configuration file. The checkout itself is never changed.

set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

usage() {
  cat <<EOF
Usage: build-tree.sh [options]

Copies the pi-gen checkout into the tree, without its git history, then:
  - adds the stage of this repository as stage-mypi;
  - removes stage2/EXPORT_IMAGE, so that one image is made, of the system
    as stage-mypi leaves it, and none of the system as stage2 leaves it;
  - writes the configuration file 'config': the name of the image, the
    stages to run (stage0, stage1, stage2, stage-mypi) and the compression
    of the image (xz).

Options:
  --source DIR           The pi-gen checkout (default: build/pi-gen-src of
                         the repository, or \$PI_GEN_SRC_DIR).
  --stage DIR            The stage to add (default: stage of the repository,
                         or \$STAGE_SRC_DIR).
  --tree DIR             The tree to assemble, emptied first (default:
                         build/pi-gen of the repository, or \$TREE_DIR).
  -h, --help             Print this help.
  --version              Print the version.

The tree must be missing, empty or a tree assembled by this script:
anything else is left alone and the script stops.
EOF
}

src_dir=${PI_GEN_SRC_DIR:-$ROOT_DIR/build/pi-gen-src}
stage_dir=${STAGE_SRC_DIR:-$ROOT_DIR/stage}
tree_dir=${TREE_DIR:-$ROOT_DIR/build/pi-gen}
# Marks a tree assembled by this script, which may be emptied; it holds the
# pi-gen commit the tree was copied from.
marker=.mypi-tree
# The stages the image is made of, in the order they run.
stages="stage0 stage1 stage2 stage-mypi"

while [ $# -gt 0 ]; do
  case "$1" in
    --source) src_dir=$(option_value "$1" $# "${2:-}"); shift ;;
    --stage) stage_dir=$(option_value "$1" $# "${2:-}"); shift ;;
    --tree) tree_dir=$(option_value "$1" $# "${2:-}"); shift ;;
    -h | --help) usage; exit 0 ;;
    --version) echo "build-tree.sh (mypi) $MYPI_VERSION"; exit 0 ;;
    *) usage_error "unknown argument: $1" ;;
  esac
  shift
done

{ [ -f "$src_dir/build-docker.sh" ] && [ -e "$src_dir/.git" ]; } ||
  die "no pi-gen checkout in $src_dir: run fetch-pi-gen.sh first"
commit=$(git -C "$src_dir" rev-parse --verify 'HEAD^{commit}') ||
  die "cannot read the commit of $src_dir"
[ -f "$stage_dir/prerun.sh" ] || die "no stage in $stage_dir"
# The image is made from the stages holding EXPORT_IMAGE: pi-gen is expected
# to make its own from stage2.
[ -f "$src_dir/stage2/EXPORT_IMAGE" ] ||
  die "$src_dir/stage2/EXPORT_IMAGE not found: this pi-gen is not laid out as expected"

if [ -e "$tree_dir" ] && [ -n "$(ls -A "$tree_dir")" ] && [ ! -f "$tree_dir/$marker" ]; then
  die "$tree_dir is not empty and is not a tree of this script: remove it or change --tree"
fi
rm -rf "$tree_dir"
mkdir -p "$tree_dir"
printf '%s\n' "$commit" > "$tree_dir/$marker"

cp -a "$src_dir/." "$tree_dir/"
rm -rf "$tree_dir/.git"
rm "$tree_dir/stage2/EXPORT_IMAGE"
cp -a "$stage_dir" "$tree_dir/stage-mypi"

{
  echo "# Written by build-tree.sh of mypi $MYPI_VERSION for pi-gen $commit."
  echo "# It is written again at every run: do not edit it."
  printf 'IMG_NAME=%q\n' mypi
  printf 'STAGE_LIST=%q\n' "$stages"
  printf 'DEPLOY_COMPRESSION=%q\n' xz
} > "$tree_dir/config"

echo "==> tree: $tree_dir (pi-gen $commit)"
