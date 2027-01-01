#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Stands in for the nmcli of NetworkManager in the tests, with the part of
# its command line the scripts of the image use. Its state is the directory
# NM_STATE:
#   log          every command line it was called with, one per line
#   devices      the interfaces NetworkManager knows, one per line
#   profiles/    one file per connection profile, holding its settings
#   active       the profile active on the Wi-Fi interface, if any
#   fail-up      the profiles that cannot be brought up, one per line
#   scan         the network names a scan finds, one per line

set -euo pipefail

state=${NM_STATE:?}
mkdir -p "$state/profiles"
touch "$state/devices" "$state/active" "$state/fail-up" "$state/scan"
printf '%s\n' "$*" >> "$state/log"

# The options before the object: only their effect on the output matters.
fields=""
while [ $# -gt 0 ]; do
  case "$1" in
    -t) ;;
    -f | -g) fields=$2; shift ;;
    --wait) shift ;;
    *) break ;;
  esac
  shift
done

case "${1:-} ${2:-}" in
  "connection show")
    ls "$state/profiles"
    ;;
  "connection add")
    shift 2
    name=""
    args=("$@")
    while [ $# -gt 0 ]; do
      [ "$1" != con-name ] || name=$2
      shift
    done
    [ -n "$name" ] || exit 2
    printf '%s\n' "${args[@]}" > "$state/profiles/$name"
    ;;
  "connection modify")
    name=$3
    [ -f "$state/profiles/$name" ] || { echo "Error: unknown connection '$name'." >&2; exit 10; }
    shift 3
    printf '%s\n' "$@" >> "$state/profiles/$name"
    while [ $# -gt 0 ]; do
      if [ "$1" = connection.id ]; then
        mv "$state/profiles/$name" "$state/profiles/$2"
        [ "$(cat "$state/active")" != "$name" ] || printf '%s\n' "$2" > "$state/active"
        name=$2
      fi
      shift
    done
    ;;
  "connection up")
    name=$3
    [ -f "$state/profiles/$name" ] || { echo "Error: unknown connection '$name'." >&2; exit 10; }
    if grep -Fxq "$name" "$state/fail-up"; then
      echo "Error: Connection activation failed." >&2
      exit 4
    fi
    printf '%s\n' "$name" > "$state/active"
    ;;
  "connection down")
    [ "$(cat "$state/active")" = "$3" ] || { echo "Error: '$3' is not an active connection." >&2; exit 10; }
    : > "$state/active"
    ;;
  "connection delete")
    [ -f "$state/profiles/$3" ] || { echo "Error: unknown connection '$3'." >&2; exit 10; }
    rm "$state/profiles/$3"
    [ "$(cat "$state/active")" != "$3" ] || : > "$state/active"
    ;;
  "device status")
    cat "$state/devices"
    ;;
  "device show")
    grep -Fxq "$3" "$state/devices" || { echo "Error: Device '$3' not found." >&2; exit 10; }
    active=$(cat "$state/active")
    state_text="30 (disconnected)"
    [ -z "$active" ] || state_text="100 (connected)"
    case "$fields" in
      GENERAL.STATE) echo "$state_text" ;;
      GENERAL.CONNECTION) echo "$active" ;;
      *) printf 'GENERAL.STATE:%s\nGENERAL.CONNECTION:%s\n' "$state_text" "$active" ;;
    esac
    ;;
  "device wifi")
    cat "$state/scan"
    ;;
  *)
    echo "nmcli stand-in: unexpected command: $*" >&2
    exit 2
    ;;
esac
