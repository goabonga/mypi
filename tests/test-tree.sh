#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# The tree assembled by build-tree.sh from a local repository standing in
# for pi-gen.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

build_tree=$SCRIPTS_DIR/build-tree.sh
upstream=$TMP_DIR/upstream
tree=$TMP_DIR/tree

run "$build_tree" --help
assert_status 0 "--help"
assert_contains "Usage: build-tree.sh" "--help"

run "$build_tree" --version
assert_status 0 "--version"
assert_contains "build-tree.sh (mypi) " "--version"

run "$build_tree" --bogus
assert_status 2 "unknown option"

run "$build_tree" --tree
assert_status 2 "option without its value"

# Without a pi-gen checkout nothing is assembled.
mkdir "$TMP_DIR/empty"
run "$build_tree" --source "$TMP_DIR/empty" --tree "$tree"
assert_status 1 "no checkout"
assert_contains "run fetch-pi-gen.sh first" "no checkout"
assert_no_path "$tree" "no checkout"

make_pi_gen "$upstream" "$TMP_DIR/pi-gen.pin"
commit=$(git -C "$upstream" rev-parse HEAD)

run "$build_tree" --source "$upstream" --stage "$TMP_DIR/empty" --tree "$tree"
assert_status 1 "no stage"
assert_contains "no stage in" "no stage"
assert_no_path "$tree" "no stage"

# The tree is pi-gen without its history, with the stage of the repository.
run "$build_tree" --source "$upstream" --tree "$tree"
assert_status 0 "assemble"
assert_contains "$tree (pi-gen $commit)" "assemble"
assert_file "$tree/build-docker.sh" "pi-gen files"
assert_file "$tree/stage2/01-sys-tweaks/00-packages" "pi-gen files"
assert_no_path "$tree/.git" "git history"
assert_eq "$commit" "$(cat "$tree/.mypi-tree")" "commit of the tree"
checks=$((checks + 1))
[ -x "$tree/build-docker.sh" ] || fail "build-docker.sh is not executable in the tree"

# One image is made, from the stage of the repository.
assert_no_path "$tree/stage2/EXPORT_IMAGE" "image of stage2"
assert_file "$tree/stage-mypi/EXPORT_IMAGE" "image of the stage"
checks=$((checks + 1))
[ -x "$tree/stage-mypi/prerun.sh" ] || fail "prerun.sh of the stage is not executable"
assert_file "$upstream/stage2/EXPORT_IMAGE" "the checkout is not changed"

# The configuration is what pi-gen sources.
assert_file "$tree/config" "config"
config=$(
  # shellcheck source=/dev/null
  . "$tree/config"
  printf '%s|%s|%s' "$IMG_NAME" "$STAGE_LIST" "$DEPLOY_COMPRESSION"
)
assert_eq "mypi|stage0 stage1 stage2 stage-mypi|xz" "$config" "config"
for stage in stage0 stage1 stage2 stage-mypi; do
  checks=$((checks + 1))
  [ -d "$tree/$stage" ] || fail "stage $stage of the list is not in the tree"
done

# The suffix of the stage leaves the name of the image alone.
suffix=$(
  # shellcheck source=/dev/null
  . "$tree/stage-mypi/EXPORT_IMAGE"
  printf '%s' "[$IMG_SUFFIX]"
)
assert_eq "[]" "$suffix" "suffix of the image"

# A second run starts again from the checkout.
touch "$tree/stray"
PI_GEN_SRC_DIR=$upstream TREE_DIR=$tree run "$build_tree"
assert_status 0 "second run"
assert_no_path "$tree/stray" "second run empties the tree"
assert_file "$tree/config" "second run"

# Another stage can be named.
mkdir "$TMP_DIR/stage"
touch "$TMP_DIR/stage/prerun.sh" "$TMP_DIR/stage/mark"
STAGE_SRC_DIR=$TMP_DIR/stage run "$build_tree" --source "$upstream" --tree "$tree"
assert_status 0 "another stage"
assert_file "$tree/stage-mypi/mark" "another stage"

# A directory that is not a tree of the script is left alone.
mkdir "$TMP_DIR/other"
echo keep > "$TMP_DIR/other/file"
run "$build_tree" --source "$upstream" --tree "$TMP_DIR/other"
assert_status 1 "foreign directory"
assert_contains "is not a tree of this script" "foreign directory"
assert_eq keep "$(cat "$TMP_DIR/other/file")" "foreign directory is untouched"

# A pi-gen that makes no image from stage2 is not the one expected.
git -C "$upstream" rm --quiet stage2/EXPORT_IMAGE
run "$build_tree" --source "$upstream" --tree "$TMP_DIR/tree2"
assert_status 1 "unexpected pi-gen"
assert_contains "not laid out as expected" "unexpected pi-gen"
assert_no_path "$TMP_DIR/tree2" "unexpected pi-gen"

finish
