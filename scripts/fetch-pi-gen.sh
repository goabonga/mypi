#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Fetches pi-gen at the commit pinned in pi-gen.pin. The checkout is the
# untouched source that build-tree.sh copies: nothing is edited in it.

set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

usage() {
  cat <<EOF
Usage: fetch-pi-gen.sh [options]

Checks out pi-gen at the pinned commit. Only that commit is downloaded. A
checkout already at the pinned commit is not downloaded again; in both cases
the files that are not part of the commit are removed from it.

Options:
  --pin FILE             The file naming the repository and the commit, as
                         PI_GEN_REPOSITORY=URL and PI_GEN_COMMIT=SHA lines
                         (default: pi-gen.pin of the repository, or \$PIN_FILE).
  --dir DIR              Where pi-gen is checked out (default: build/pi-gen-src
                         of the repository, or \$PI_GEN_SRC_DIR).
  --print                Print the pinned repository and commit, and stop.
  -h, --help             Print this help.
  --version              Print the version.

DIR must be missing, empty or a checkout made by this script: anything else
is left alone and the script stops.
EOF
}

pin_file=${PIN_FILE:-$ROOT_DIR/pi-gen.pin}
src_dir=${PI_GEN_SRC_DIR:-$ROOT_DIR/build/pi-gen-src}
print=0
# Marks a checkout made by this script, which may be reset and cleaned.
marker=.git/mypi-fetch

while [ $# -gt 0 ]; do
  case "$1" in
    --pin) pin_file=$(option_value "$1" $# "${2:-}"); shift ;;
    --dir) src_dir=$(option_value "$1" $# "${2:-}"); shift ;;
    --print) print=1 ;;
    -h | --help) usage; exit 0 ;;
    --version) echo "fetch-pi-gen.sh (mypi) $MYPI_VERSION"; exit 0 ;;
    *) usage_error "unknown argument: $1" ;;
  esac
  shift
done

read_settings "$pin_file" "PI_GEN_REPOSITORY PI_GEN_COMMIT"
repository=${settings[PI_GEN_REPOSITORY]:-}
commit=${settings[PI_GEN_COMMIT]:-}
[ -n "$repository" ] || die "$pin_file: PI_GEN_REPOSITORY is not set"
[[ $commit =~ ^[0-9a-f]{40}$ ]] ||
  die "$pin_file: PI_GEN_COMMIT is not a full commit identifier: $commit"

if [ "$print" -eq 1 ]; then
  printf '%s\n%s\n' "$repository" "$commit"
  exit 0
fi

command -v git > /dev/null || die "git not found"

if [ -e "$src_dir" ] && [ -n "$(ls -A "$src_dir")" ] && [ ! -f "$src_dir/$marker" ]; then
  die "$src_dir is not empty and is not a checkout of this script: remove it or change --dir"
fi

if [ ! -f "$src_dir/$marker" ]; then
  mkdir -p "$src_dir"
  git -C "$src_dir" init --quiet
  touch "$src_dir/$marker"
fi

if [ "$(git -C "$src_dir" rev-parse --quiet --verify 'HEAD^{commit}' || true)" = "$commit" ]; then
  echo "==> pi-gen already at $commit"
else
  echo "==> fetching $commit from $repository"
  git -C "$src_dir" fetch --quiet --depth 1 "$repository" "$commit" ||
    die "cannot fetch $commit from $repository"
  git -C "$src_dir" checkout --quiet --force --detach "$commit" ||
    die "cannot check out $commit in $src_dir"
fi

git -C "$src_dir" reset --quiet --hard "$commit"
git -C "$src_dir" clean --quiet -ffdx
echo "==> pi-gen: $src_dir"
