#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Shared by the tests, which source it: a temporary directory, a command
# runner, the assertions and a stand-in for the pi-gen repository. The tests
# need neither root, network nor a container engine.

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck disable=SC2034  # read by the tests sourcing this file
SCRIPTS_DIR=$ROOT_DIR/scripts
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

checks=0
failures=0

# Runs a command; its output (stdout and stderr) goes to $output and its exit
# status to $status.
run() {
  status=0
  output=$("$@" 2>&1) || status=$?
}

fail() {
  failures=$((failures + 1))
  echo "FAIL: $*" >&2
}

# Usage: assert_eq EXPECTED ACTUAL WHAT
assert_eq() {
  checks=$((checks + 1))
  [ "$1" = "$2" ] || fail "$3: expected '$1', got '$2'"
}

# Usage: assert_status EXPECTED WHAT (after run)
assert_status() {
  checks=$((checks + 1))
  [ "$status" -eq "$1" ] || fail "$2: expected status $1, got $status: $output"
}

# Usage: assert_contains TEXT WHAT (in $output, after run)
assert_contains() {
  checks=$((checks + 1))
  [[ $output == *"$1"* ]] || fail "$2: '$1' not found in: $output"
}

# Usage: assert_not_contains TEXT WHAT (in $output, after run)
assert_not_contains() {
  checks=$((checks + 1))
  [[ $output != *"$1"* ]] || fail "$2: '$1' found in: $output"
}

# Usage: assert_file FILE WHAT
assert_file() {
  checks=$((checks + 1))
  [ -f "$1" ] || fail "$2: no file $1"
}

# Usage: assert_no_path PATH WHAT
assert_no_path() {
  checks=$((checks + 1))
  [ ! -e "$1" ] || fail "$2: $1 exists"
}

# Creates in DIR a git repository standing in for pi-gen, with one commit
# holding the files the scripts rely on, and a pin file naming that commit.
# Usage: make_pi_gen DIR PIN_FILE
make_pi_gen() {
  local dir=$1 pin=$2
  mkdir -p "$dir/stage0" "$dir/stage1" "$dir/stage2/01-sys-tweaks"
  printf '#!/bin/bash -e\n' > "$dir/build.sh"
  printf '#!/usr/bin/env bash\n' > "$dir/build-docker.sh"
  chmod +x "$dir/build.sh" "$dir/build-docker.sh"
  echo 'IMG_SUFFIX="-lite"' > "$dir/stage2/EXPORT_IMAGE"
  touch "$dir/stage0/prerun.sh" "$dir/stage1/prerun.sh" "$dir/stage2/prerun.sh" \
    "$dir/stage2/01-sys-tweaks/00-packages"
  git -C "$dir" init --quiet
  git -C "$dir" add .
  git -C "$dir" -c user.name=test -c user.email=test@example.org \
    -c commit.gpgsign=false commit --quiet -m "pi-gen"
  printf 'PI_GEN_REPOSITORY=%s\nPI_GEN_COMMIT=%s\n' \
    "file://$dir" "$(git -C "$dir" rev-parse HEAD)" > "$pin"
}

# Runs a step of the stage of an assembled tree as pi-gen does: from its
# directory, with the configuration in the environment and the root of the
# system. What the step runs in the system is not run: it is added to
# chroot.log in the root.
# Usage: run_stage_step TREE STEP ROOTFS
run_stage_step() {
  run env -i PATH="$PATH" ROOTFS_DIR="$3" bash -c '
    on_chroot() { cat >> "$ROOTFS_DIR/chroot.log"; }
    export -f on_chroot
    set -a
    . "$1/config"
    : "${FIRST_USER_NAME:=pi}"
    set +a
    cd "$1/stage-mypi/$2" && ./00-run.sh
  ' bash "$1" "$2"
}

# Prints the result of the test file and returns its exit status.
finish() {
  if [ "$failures" -gt 0 ]; then
    echo "${0##*/}: $failures of $checks checks failed" >&2
    return 1
  fi
  echo "${0##*/}: $checks checks passed"
}
