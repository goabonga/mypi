#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Assembles the tree pi-gen builds the image from: a copy of the pi-gen
# checked out by fetch-pi-gen.sh, the stage of this repository and the
# configuration file, which carries the settings of the image. The checkout
# itself is never changed.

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
    stages to run (stage0, stage1, stage2, stage-mypi), the compression
    of the image (xz) and the settings of the image.

The settings are pi-gen variables, read from a file of KEY=value lines:
blank lines and lines starting with '#' are ignored, the value runs to the
end of the line and is taken as it is, without quotes. The keys are:
  TARGET_HOSTNAME        The host name.
  FIRST_USER_NAME        The name of the user.
  FIRST_USER_PASS        The password of the user.
  DISABLE_FIRST_BOOT_USER_RENAME
                         1 keeps the user as it is; otherwise the first
                         boot asks for a user on the console. Needs
                         FIRST_USER_PASS.
  PASSWORDLESS_SUDO      1 lets the user run sudo without its password.
  ENABLE_SSH             1 starts the SSH server.
  PUBKEY_SSH_FIRST_USER  The public key the user logs in with over SSH.
  PUBKEY_ONLY_SSH        1 refuses the passwords over SSH. Needs
                         PUBKEY_SSH_FIRST_USER.
  LOCALE_DEFAULT         The locale, for example fr_FR.UTF-8.
  KEYBOARD_KEYMAP        The keyboard map, for example fr.
  KEYBOARD_LAYOUT        The keyboard layout, for example French.
  TIMEZONE_DEFAULT       The time zone, for example Europe/Paris.
  WPA_COUNTRY            The country whose Wi-Fi rules apply, as two
                         capital letters; it unblocks the Wi-Fi.
A key left out keeps the default of pi-gen.

The other keys are read by stage-mypi:
  EXPIRE_FIRST_USER_PASS 1 makes the first login change the password of
                         the user. Needs FIRST_USER_PASS.
  WIFI_SSID              The name of the Wi-Fi network to join on the first
                         boot. Needs WPA_COUNTRY and WIFI_PASSWORD.
  WIFI_PASSWORD          Its password, of 8 to 63 characters.
  AP_PASSWORD            The password, of 8 to 63 characters, of the Wi-Fi
                         access point the system starts on its first boot.
                         Needs WPA_COUNTRY; not with WIFI_SSID.
  AP_SSID                The start of the name of the access point, of 1 to
                         27 letters, digits, '-' or '_' (default: mypi).
                         Needs AP_PASSWORD.

Options:
  --source DIR           The pi-gen checkout (default: build/pi-gen-src of
                         the repository, or \$PI_GEN_SRC_DIR).
  --stage DIR            The stage to add (default: stage of the repository,
                         or \$STAGE_SRC_DIR).
  --tree DIR             The tree to assemble, emptied first (default:
                         build/pi-gen of the repository, or \$TREE_DIR).
  --settings FILE        The settings of the image (default: \$SETTINGS_FILE,
                         or image.conf of the repository when it exists).
  -h, --help             Print this help.
  --version              Print the version.

The tree must be missing, empty or a tree assembled by this script:
anything else is left alone and the script stops. The configuration file
holds the passwords of the settings: only its owner can read it.
EOF
}

src_dir=${PI_GEN_SRC_DIR:-$ROOT_DIR/build/pi-gen-src}
stage_dir=${STAGE_SRC_DIR:-$ROOT_DIR/stage}
tree_dir=${TREE_DIR:-$ROOT_DIR/build/pi-gen}
settings_file=${SETTINGS_FILE:-}
# The pi-gen variables a settings file may set, in the order they are
# written to the configuration.
settings_keys=(
  TARGET_HOSTNAME FIRST_USER_NAME FIRST_USER_PASS
  DISABLE_FIRST_BOOT_USER_RENAME PASSWORDLESS_SUDO ENABLE_SSH
  PUBKEY_SSH_FIRST_USER PUBKEY_ONLY_SSH LOCALE_DEFAULT KEYBOARD_KEYMAP
  KEYBOARD_LAYOUT TIMEZONE_DEFAULT WPA_COUNTRY
)
# The settings read by the stage of this repository, exported to it.
stage_keys=(EXPIRE_FIRST_USER_PASS WIFI_SSID WIFI_PASSWORD AP_PASSWORD AP_SSID)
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
    --settings) settings_file=$(option_value "$1" $# "${2:-}"); shift ;;
    -h | --help) usage; exit 0 ;;
    --version) echo "build-tree.sh (mypi) $MYPI_VERSION"; exit 0 ;;
    *) usage_error "unknown argument: $1" ;;
  esac
  shift
done

# Fails unless the setting KEY, when it is set, matches the pattern.
# Usage: check_setting KEY PATTERN WHAT
check_setting() {
  [ -n "${settings[$1]+set}" ] || return 0
  [[ ${settings[$1]} =~ $2 ]] || die "$settings_file: $1 is not $3: ${settings[$1]}"
}

declare -A settings=()
if [ -z "$settings_file" ] && [ -f "$ROOT_DIR/image.conf" ]; then
  settings_file=$ROOT_DIR/image.conf
fi
if [ -n "$settings_file" ]; then
  read_settings "$settings_file" "${settings_keys[*]} ${stage_keys[*]}"
  check_setting TARGET_HOSTNAME '^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$' "a host name"
  check_setting FIRST_USER_NAME '^[a-z][-a-z0-9_]*$' "a user name"
  check_setting FIRST_USER_PASS '.' "a password"
  check_setting PUBKEY_SSH_FIRST_USER '^[a-z0-9@.-]+ [A-Za-z0-9+/=]+( .*)?$' "a public key"
  check_setting WPA_COUNTRY '^[A-Z]{2}$' "a country code of two capital letters"
  for key in DISABLE_FIRST_BOOT_USER_RENAME PASSWORDLESS_SUDO ENABLE_SSH PUBKEY_ONLY_SSH \
    EXPIRE_FIRST_USER_PASS; do
    check_setting "$key" '^[01]$' "0 or 1"
  done
  for key in LOCALE_DEFAULT KEYBOARD_KEYMAP KEYBOARD_LAYOUT TIMEZONE_DEFAULT; do
    check_setting "$key" '.' "set to a value"
  done
  check_setting WIFI_SSID '^[^[:cntrl:]]{1,32}$' "a network name of 1 to 32 characters"
  check_setting WIFI_PASSWORD '^[^[:cntrl:]]{8,63}$' "a password of 8 to 63 characters"
  if [ -n "${settings[WIFI_SSID]+set}" ] && [ -z "${settings[WIFI_PASSWORD]+set}" ]; then
    die "$settings_file: WIFI_SSID needs WIFI_PASSWORD"
  fi
  if [ -n "${settings[WIFI_PASSWORD]+set}" ] && [ -z "${settings[WIFI_SSID]+set}" ]; then
    die "$settings_file: WIFI_PASSWORD needs WIFI_SSID"
  fi
  if [ -n "${settings[WIFI_SSID]+set}" ] && [ -z "${settings[WPA_COUNTRY]+set}" ]; then
    die "$settings_file: WIFI_SSID needs WPA_COUNTRY"
  fi
  check_setting AP_PASSWORD '^[^[:cntrl:]]{8,63}$' "a password of 8 to 63 characters"
  check_setting AP_SSID '^[A-Za-z0-9_-]{1,27}$' "a name of 1 to 27 letters, digits, '-' or '_'"
  if [ -n "${settings[AP_SSID]+set}" ] && [ -z "${settings[AP_PASSWORD]+set}" ]; then
    die "$settings_file: AP_SSID needs AP_PASSWORD"
  fi
  if [ -n "${settings[AP_PASSWORD]+set}" ] && [ -z "${settings[WPA_COUNTRY]+set}" ]; then
    die "$settings_file: AP_PASSWORD needs WPA_COUNTRY"
  fi
  # One interface is either the access point or the client of a network.
  if [ -n "${settings[AP_PASSWORD]+set}" ] && [ -n "${settings[WIFI_SSID]+set}" ]; then
    die "$settings_file: AP_PASSWORD and WIFI_SSID cannot both be set"
  fi
  if [ "${settings[EXPIRE_FIRST_USER_PASS]:-0}" = 1 ] && [ -z "${settings[FIRST_USER_PASS]:-}" ]; then
    die "$settings_file: EXPIRE_FIRST_USER_PASS=1 needs FIRST_USER_PASS"
  fi
  # pi-gen refuses these too, but only once the build has started.
  if [ "${settings[DISABLE_FIRST_BOOT_USER_RENAME]:-0}" = 1 ] && [ -z "${settings[FIRST_USER_PASS]:-}" ]; then
    die "$settings_file: DISABLE_FIRST_BOOT_USER_RENAME=1 needs FIRST_USER_PASS"
  fi
  if [ "${settings[PUBKEY_ONLY_SSH]:-0}" = 1 ] && [ -z "${settings[PUBKEY_SSH_FIRST_USER]:-}" ]; then
    die "$settings_file: PUBKEY_ONLY_SSH=1 needs PUBKEY_SSH_FIRST_USER"
  fi
fi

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

# The configuration may hold passwords.
(umask 077 && : > "$tree_dir/config")
{
  echo "# Written by build-tree.sh of mypi $MYPI_VERSION for pi-gen $commit."
  echo "# It is written again at every run: do not edit it."
  printf 'IMG_NAME=%q\n' mypi
  printf 'STAGE_LIST=%q\n' "$stages"
  printf 'DEPLOY_COMPRESSION=%q\n' xz
  for key in "${settings_keys[@]}"; do
    [ -z "${settings[$key]+set}" ] || printf '%s=%q\n' "$key" "${settings[$key]}"
  done
  for key in "${stage_keys[@]}"; do
    [ -z "${settings[$key]+set}" ] || printf 'export %s=%q\n' "$key" "${settings[$key]}"
  done
} > "$tree_dir/config"

echo "==> tree: $tree_dir (pi-gen $commit)"
echo "==> settings: ${settings_file:-none}"
