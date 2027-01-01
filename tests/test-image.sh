#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# The command line of build-image.sh, the command printed by --dry-run and
# the run of a build-docker.sh standing in for the one of pi-gen: no
# container is started.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

build_image=$SCRIPTS_DIR/build-image.sh
upstream=$TMP_DIR/upstream
tree=$TMP_DIR/tree
out=$TMP_DIR/out

run "$build_image" --help
assert_status 0 "--help"
assert_contains "Usage: build-image.sh" "--help"

run "$build_image" --version
assert_status 0 "--version"
assert_contains "build-image.sh (mypi) " "--version"

run "$build_image" --bogus
assert_status 2 "unknown option"

run "$build_image" --docker
assert_status 2 "option without its value"

# A directory that build-tree.sh did not assemble is refused.
mkdir "$tree"
run "$build_image" --tree "$tree" --out-dir "$out" --dry-run
assert_status 1 "not an assembled tree"
assert_contains "run build-tree.sh first" "not an assembled tree"
rmdir "$tree"

make_pi_gen "$upstream" "$TMP_DIR/pi-gen.pin"
commit=$(git -C "$upstream" rev-parse HEAD)
"$SCRIPTS_DIR/build-tree.sh" --source "$upstream" --tree "$tree" > /dev/null

# --dry-run prints the command and runs nothing.
run "$build_image" --tree "$tree" --out-dir "$out" --dry-run
assert_status 0 "--dry-run"
assert_eq "cd $tree && env GIT_HASH=$commit DOCKER=docker ./build-docker.sh -c $tree/config" "$output" "--dry-run"
assert_no_path "$out" "--dry-run creates no directory"

TREE_DIR=$tree OUT_DIR=$out DOCKER=podman run "$build_image" --dry-run
assert_eq "cd $tree && env GIT_HASH=$commit DOCKER=podman ./build-docker.sh -c $tree/config" "$output" "environment"

run "$build_image" --tree "$tree" --docker podman --continue --keep-container --dry-run
assert_eq "cd $tree && env GIT_HASH=$commit DOCKER=podman CONTINUE=1 PRESERVE_CONTAINER=1 ./build-docker.sh -c $tree/config" "$output" "--continue and --keep-container"

# A container engine that is not installed stops the script.
run "$build_image" --tree "$tree" --out-dir "$out" --docker "$TMP_DIR/no-engine"
assert_status 1 "missing container engine"
assert_contains "no-engine not found" "missing container engine"

# The stand-in records how it is run and leaves an image in deploy.
cat > "$tree/build-docker.sh" <<'EOF'
#!/usr/bin/env bash
set -eu
printf '%s|%s|%s|%s|%s\n' "$PWD" "$*" "$GIT_HASH" "$DOCKER" "${CONTINUE:-0}" > "$RECORD"
[ "${FAIL:-0}" = 0 ] || exit 3
[ "${EMPTY:-0}" = 0 ] || exit 0
mkdir -p deploy
echo image > deploy/2027-01-01-mypi.img.xz
echo log > deploy/build.log
EOF
export RECORD=$TMP_DIR/record

mkdir "$tree/deploy"
touch "$tree/deploy/older.img.xz"
run "$build_image" --tree "$tree" --out-dir "$out" --docker true
assert_status 0 "build"
assert_eq "$tree|-c $tree/config|$commit|true|0" "$(cat "$RECORD")" "how build-docker.sh is run"
assert_contains "==> image: $out/2027-01-01-mypi.img.xz" "build"
assert_eq image "$(cat "$out/2027-01-01-mypi.img.xz")" "image moved to the output directory"
assert_file "$out/build.log" "log moved to the output directory"
assert_no_path "$out/older.img.xz" "what an earlier build left is not kept"
assert_no_path "$tree/deploy" "deploy directory of the tree"

# A tree named by a relative path is built from its absolute path.
run env -C "$TMP_DIR" "$build_image" --tree tree --out-dir "$out" --docker true --continue
assert_status 0 "relative tree"
assert_eq "$tree|-c $tree/config|$commit|true|1" "$(cat "$RECORD")" "relative tree and --continue"

# A build that fails, or that makes nothing, stops the script.
FAIL=1 run "$build_image" --tree "$tree" --out-dir "$TMP_DIR/out2" --docker true
assert_status 1 "failed build"
assert_contains "build-docker.sh failed" "failed build"
assert_no_path "$TMP_DIR/out2" "failed build"

EMPTY=1 run "$build_image" --tree "$tree" --out-dir "$TMP_DIR/out2" --docker true
assert_status 1 "build without image"
assert_contains "left nothing in $tree/deploy" "build without image"
assert_no_path "$TMP_DIR/out2" "build without image"

finish
