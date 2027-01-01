#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Checks the formatting of text files without modifying them: no tab, no
# carriage return, no trailing blank, a final newline and, for the shell
# scripts, the shebang and the license header on the first three lines.
#
# Usage: format-check.sh FILE...

set -euo pipefail

[ $# -gt 0 ] || { echo "usage: format-check.sh FILE..." >&2; exit 2; }

status=0
fail() {
  echo "$1" >&2
  status=1
}

for file in "$@"; do
  [ -f "$file" ] || { fail "$file: not found"; continue; }
  if matches=$(grep -n $'\t' "$file"); then
    fail "$file: tab on line(s) $(cut -d: -f1 <<< "$matches" | paste -sd,)"
  fi
  if matches=$(grep -n $'\r' "$file"); then
    fail "$file: carriage return on line(s) $(cut -d: -f1 <<< "$matches" | paste -sd,)"
  fi
  if matches=$(grep -n ' $' "$file"); then
    fail "$file: trailing blank on line(s) $(cut -d: -f1 <<< "$matches" | paste -sd,)"
  fi
  if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then
    fail "$file: no newline at the end of the file"
  fi
  case "$file" in
    *.sh)
      [ "$(sed -n 1p "$file")" = '#!/usr/bin/env bash' ] ||
        fail "$file: line 1 is not '#!/usr/bin/env bash'"
      [ "$(sed -n 2p "$file")" = '# SPDX-License-Identifier: MIT' ] ||
        fail "$file: line 2 is not the SPDX license identifier"
      [ "$(sed -n 3p "$file")" = '# Copyright (c) 2027 Chris <goabonga@pm.me>' ] ||
        fail "$file: line 3 is not the copyright notice"
      ;;
  esac
done

exit "$status"
