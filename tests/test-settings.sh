#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# The settings file read by build-tree.sh and what it writes of it to the
# configuration of pi-gen.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

build_tree=$SCRIPTS_DIR/build-tree.sh
upstream=$TMP_DIR/upstream
tree=$TMP_DIR/tree
conf=$TMP_DIR/image.conf

make_pi_gen "$upstream" "$TMP_DIR/pi-gen.pin"

# Assembles the tree with the settings file of the test.
assemble() {
  run "$build_tree" --source "$upstream" --tree "$tree" --settings "$conf"
}

# Prints the value a variable has once the configuration is sourced.
# Usage: config_value NAME
config_value() {
  (
    # shellcheck source=/dev/null
    . "$tree/config"
    printf '%s' "${!1-<unset>}"
  )
}

# Usage: assert_refused TEXT WHAT, after writing the settings file.
assert_refused() {
  rm -rf "$tree"
  assemble
  assert_status 1 "$2"
  assert_contains "$1" "$2"
  assert_no_path "$tree" "$2: nothing is assembled"
}

# The example is a valid settings file, and every key of it is written.
run "$build_tree" --source "$upstream" --tree "$tree" --settings "$ROOT_DIR/examples/image.conf"
assert_status 0 "example"
assert_contains "settings: $ROOT_DIR/examples/image.conf" "example"
assert_eq mypi "$(config_value TARGET_HOSTNAME)" "example: TARGET_HOSTNAME"
assert_eq pi "$(config_value FIRST_USER_NAME)" "example: FIRST_USER_NAME"
assert_eq change-me "$(config_value FIRST_USER_PASS)" "example: FIRST_USER_PASS"
assert_eq 1 "$(config_value DISABLE_FIRST_BOOT_USER_RENAME)" "example: DISABLE_FIRST_BOOT_USER_RENAME"
assert_eq 1 "$(config_value ENABLE_SSH)" "example: ENABLE_SSH"
assert_eq 1 "$(config_value PUBKEY_ONLY_SSH)" "example: PUBKEY_ONLY_SSH"
assert_eq fr_FR.UTF-8 "$(config_value LOCALE_DEFAULT)" "example: LOCALE_DEFAULT"
assert_eq fr "$(config_value KEYBOARD_KEYMAP)" "example: KEYBOARD_KEYMAP"
assert_eq French "$(config_value KEYBOARD_LAYOUT)" "example: KEYBOARD_LAYOUT"
assert_eq Europe/Paris "$(config_value TIMEZONE_DEFAULT)" "example: TIMEZONE_DEFAULT"
assert_eq FR "$(config_value WPA_COUNTRY)" "example: WPA_COUNTRY"
checks=$((checks + 1))
[[ $(config_value PUBKEY_SSH_FIRST_USER) == "ssh-ed25519 "*" user@host" ]] ||
  fail "example: PUBKEY_SSH_FIRST_USER: $(config_value PUBKEY_SSH_FIRST_USER)"
assert_eq "mypi|xz" "$(config_value IMG_NAME)|$(config_value DEPLOY_COMPRESSION)" "example: the rest of the configuration"
assert_eq 600 "$(stat -c %a "$tree/config")" "the configuration is private"

# The settings of the released image are valid: a user kept with a password
# to change, SSH, and the access point.
run "$build_tree" --source "$upstream" --tree "$tree" --settings "$ROOT_DIR/release.conf"
assert_status 0 "release settings"
assert_eq mypi "$(config_value TARGET_HOSTNAME)" "release: TARGET_HOSTNAME"
assert_eq mypi "$(config_value FIRST_USER_NAME)" "release: FIRST_USER_NAME"
assert_eq 1 "$(config_value DISABLE_FIRST_BOOT_USER_RENAME)" "release: DISABLE_FIRST_BOOT_USER_RENAME"
assert_eq 1 "$(config_value EXPIRE_FIRST_USER_PASS)" "release: EXPIRE_FIRST_USER_PASS"
assert_eq 1 "$(config_value ENABLE_SSH)" "release: ENABLE_SSH"
assert_eq FR "$(config_value WPA_COUNTRY)" "release: WPA_COUNTRY"
assert_eq mypi "$(config_value AP_SSID)" "release: AP_SSID"
assert_eq "$(config_value FIRST_USER_PASS)" "$(config_value AP_PASSWORD)" "release: one password to remember"
assert_eq "<unset>" "$(config_value PUBKEY_SSH_FIRST_USER)" "release: no key of anyone"
assert_eq "<unset>" "$(config_value WIFI_SSID)" "release: no network of anyone"

# A key left out is not written, and the environment names the file too.
printf '# only the name\n\n  TARGET_HOSTNAME = attic  \n' > "$conf"
SETTINGS_FILE=$conf run "$build_tree" --source "$upstream" --tree "$tree"
assert_status 0 "SETTINGS_FILE"
assert_eq attic "$(config_value TARGET_HOSTNAME)" "blanks around the key and the value"
assert_eq "<unset>" "$(config_value FIRST_USER_NAME)" "key left out"
assert_eq "<unset>" "$(config_value ENABLE_SSH)" "key left out"

# A value is taken as it is: nothing of it is run or expanded.
# shellcheck disable=SC2016  # the text must reach the file unexpanded
printf 'FIRST_USER_PASS=a b"c'"'"'d $(touch %s) $HOME \\ #e\n' "$TMP_DIR/ran" > "$conf"
assemble
assert_status 0 "special characters"
# shellcheck disable=SC2016
assert_eq 'a b"c'"'"'d $(touch '"$TMP_DIR/ran"') $HOME \ #e' "$(config_value FIRST_USER_PASS)" "special characters"
assert_no_path "$TMP_DIR/ran" "special characters: nothing is run"

# A settings file that is not there stops the script.
rm -rf "$tree"
run "$build_tree" --source "$upstream" --tree "$tree" --settings "$TMP_DIR/missing.conf"
assert_status 1 "missing settings file"
assert_contains "file not found" "missing settings file"
assert_no_path "$tree" "missing settings file"

# What pi-gen would refuse, or get wrong, is refused before the build.
echo 'IMG_NAME=other' > "$conf"
assert_refused "$conf:1: unknown key: IMG_NAME" "unknown key"

echo 'TARGET_HOSTNAME=my_pi' > "$conf"
assert_refused "TARGET_HOSTNAME is not a host name: my_pi" "host name"

echo 'FIRST_USER_NAME=Chris' > "$conf"
assert_refused "FIRST_USER_NAME is not a user name: Chris" "user name"

echo 'FIRST_USER_PASS=' > "$conf"
assert_refused "FIRST_USER_PASS is not a password" "empty password"

echo 'ENABLE_SSH=yes' > "$conf"
assert_refused "ENABLE_SSH is not 0 or 1: yes" "flag"

echo 'WPA_COUNTRY=fr' > "$conf"
assert_refused "WPA_COUNTRY is not a country code of two capital letters: fr" "country"

echo 'PUBKEY_SSH_FIRST_USER=~/.ssh/id_ed25519.pub' > "$conf"
assert_refused "PUBKEY_SSH_FIRST_USER is not a public key" "public key"

echo 'TIMEZONE_DEFAULT=' > "$conf"
assert_refused "TIMEZONE_DEFAULT is not set to a value" "empty time zone"

printf 'FIRST_USER_NAME=pi\nDISABLE_FIRST_BOOT_USER_RENAME=1\n' > "$conf"
assert_refused "DISABLE_FIRST_BOOT_USER_RENAME=1 needs FIRST_USER_PASS" "user kept without password"

printf 'ENABLE_SSH=1\nPUBKEY_ONLY_SSH=1\n' > "$conf"
assert_refused "PUBKEY_ONLY_SSH=1 needs PUBKEY_SSH_FIRST_USER" "key only without key"

finish
