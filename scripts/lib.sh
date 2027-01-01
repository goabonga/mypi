#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Shared by the mypi scripts, which source it: the version, the messages and
# the parser of the KEY=value files.

# The version of mypi, printed by the --version option of every script.
# shellcheck disable=SC2034  # read by the scripts sourcing this file
MYPI_VERSION="0.1.0"

# The root of the repository, whatever the current directory.
ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

die() {
  echo "${0##*/}: error: $*" >&2
  exit 1
}

# Prints an error about the command line and exits with status 2.
usage_error() {
  echo "${0##*/}: $*" >&2
  echo "Try '${0##*/} --help'." >&2
  exit 2
}

# Prints the value of an option, or fails when it is missing.
# Usage: option_value OPTION COUNT [VALUE], with COUNT the number of arguments left.
option_value() {
  [ "$2" -ge 2 ] || usage_error "option $1 needs a value"
  printf '%s\n' "$3"
}

# Reads a file of KEY=value lines into the global associative array
# 'settings', adding to what it already holds. Blank lines and the lines
# starting with '#' are ignored. The value runs from the first '=' to the end of the line, without
# the blanks around it, and is taken as it is: no quotes, no expansion.
# Fails on a line that is not KEY=value, on a key that is not one of KEYS
# and on a key set twice.
# Usage: read_settings FILE KEYS, with KEYS the allowed keys separated by spaces.
read_settings() {
  local file=$1 allowed=" $2 " line key value number=0
  declare -gA settings
  [ -f "$file" ] || die "file not found: $file"
  while IFS= read -r line || [ -n "$line" ]; do
    number=$((number + 1))
    line=${line#"${line%%[![:space:]]*}"}
    line=${line%"${line##*[![:space:]]}"}
    [ -n "$line" ] || continue
    [ "${line:0:1}" != "#" ] || continue
    [[ $line =~ ^([A-Z][A-Z0-9_]*)[[:space:]]*=(.*)$ ]] ||
      die "$file:$number: not a KEY=value line: $line"
    key=${BASH_REMATCH[1]}
    value=${BASH_REMATCH[2]}
    value=${value#"${value%%[![:space:]]*}"}
    [[ $allowed == *" $key "* ]] || die "$file:$number: unknown key: $key"
    [ -z "${settings[$key]+set}" ] || die "$file:$number: key set twice: $key"
    settings[$key]=$value
  done < "$file"
}
