#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# The pin file and the checkout made by fetch-pi-gen.sh, from a local
# repository standing in for pi-gen: nothing is downloaded.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

fetch=$SCRIPTS_DIR/fetch-pi-gen.sh
upstream=$TMP_DIR/upstream
pin=$TMP_DIR/pi-gen.pin
src=$TMP_DIR/src

run "$fetch" --help
assert_status 0 "--help"
assert_contains "Usage: fetch-pi-gen.sh" "--help"

run "$fetch" --version
assert_status 0 "--version"
assert_contains "fetch-pi-gen.sh (mypi) " "--version"

run "$fetch" --bogus
assert_status 2 "unknown option"

run "$fetch" --pin
assert_status 2 "option without its value"

# The pin of the repository names a repository and a full commit identifier.
run "$fetch" --print
assert_status 0 "--print with the pin of the repository"
assert_contains "https://github.com/RPi-Distro/pi-gen.git" "pinned repository"
checks=$((checks + 1))
[[ $(tail -n 1 <<< "$output") =~ ^[0-9a-f]{40}$ ]] || fail "pinned commit: $output"

make_pi_gen "$upstream" "$pin"
commit=$(git -C "$upstream" rev-parse HEAD)

run "$fetch" --pin "$pin" --print
assert_eq "file://$upstream"$'\n'"$commit" "$output" "--print"
assert_no_path "$src" "--print checks nothing out"

PIN_FILE=$pin run "$fetch" --print
assert_eq "file://$upstream"$'\n'"$commit" "$output" "PIN_FILE"

# A pin file that cannot be trusted is refused, with the file and the line.
bad=$TMP_DIR/bad.pin
run "$fetch" --pin "$TMP_DIR/missing.pin" --print
assert_status 1 "missing pin file"
assert_contains "file not found" "missing pin file"

printf 'PI_GEN_REPOSITORY=file://x\nPI_GEN_COMMIT=abc123\n' > "$bad"
run "$fetch" --pin "$bad" --print
assert_status 1 "short commit"
assert_contains "not a full commit identifier: abc123" "short commit"

printf 'PI_GEN_COMMIT=%s\n' "$commit" > "$bad"
run "$fetch" --pin "$bad" --print
assert_status 1 "no repository"
assert_contains "PI_GEN_REPOSITORY is not set" "no repository"

printf '# a comment\n\nPI_GEN_BRANCH=arm64\n' > "$bad"
run "$fetch" --pin "$bad" --print
assert_status 1 "unknown key"
assert_contains "$bad:3: unknown key: PI_GEN_BRANCH" "unknown key"

printf 'PI_GEN_COMMIT=%s\nPI_GEN_COMMIT=%s\n' "$commit" "$commit" > "$bad"
run "$fetch" --pin "$bad" --print
assert_status 1 "key set twice"
assert_contains "$bad:2: key set twice: PI_GEN_COMMIT" "key set twice"

echo 'fetch the arm64 branch' > "$bad"
run "$fetch" --pin "$bad" --print
assert_status 1 "not a KEY=value line"
assert_contains "$bad:1: not a KEY=value line" "not a KEY=value line"

# The checkout holds the files of the pinned commit.
run "$fetch" --pin "$pin" --dir "$src"
assert_status 0 "fetch"
assert_contains "fetching $commit" "fetch"
assert_file "$src/build-docker.sh" "fetch"
assert_file "$src/stage2/EXPORT_IMAGE" "fetch"
assert_eq "$commit" "$(git -C "$src" rev-parse HEAD)" "checked out commit"

# A second run downloads nothing and undoes what was changed in the checkout.
echo changed > "$src/build.sh"
touch "$src/stray"
PI_GEN_SRC_DIR=$src run "$fetch" --pin "$pin"
assert_status 0 "second run"
assert_contains "already at $commit" "second run"
assert_no_path "$src/stray" "second run removes the files that are not of the commit"
assert_eq '#!/bin/bash -e' "$(cat "$src/build.sh")" "second run restores the changed files"

# A new pin moves the checkout to the new commit.
echo more > "$upstream/depends"
git -C "$upstream" add depends
git -C "$upstream" -c user.name=test -c user.email=test@example.org \
  -c commit.gpgsign=false commit --quiet -m "more"
newer=$(git -C "$upstream" rev-parse HEAD)
printf 'PI_GEN_REPOSITORY=%s\nPI_GEN_COMMIT=%s\n' "file://$upstream" "$newer" > "$pin"
run "$fetch" --pin "$pin" --dir "$src"
assert_status 0 "new pin"
assert_eq "$newer" "$(git -C "$src" rev-parse HEAD)" "new pin"
assert_file "$src/depends" "new pin"

# A commit the repository does not have stops the script.
printf 'PI_GEN_REPOSITORY=%s\nPI_GEN_COMMIT=%s\n' "file://$upstream" \
  "0000000000000000000000000000000000000000" > "$bad"
run "$fetch" --pin "$bad" --dir "$TMP_DIR/none"
assert_status 1 "unknown commit"
assert_contains "cannot fetch" "unknown commit"

# A directory that is not a checkout of the script is left alone.
mkdir "$TMP_DIR/other"
echo keep > "$TMP_DIR/other/file"
run "$fetch" --pin "$pin" --dir "$TMP_DIR/other"
assert_status 1 "foreign directory"
assert_contains "is not a checkout of this script" "foreign directory"
assert_eq keep "$(cat "$TMP_DIR/other/file")" "foreign directory is untouched"

finish
