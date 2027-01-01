#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Runs on the Raspberry Pi, as root, installed as /usr/local/sbin/mypi-setup.
# Asks what to change after the first boot (the password of the user, the
# Wi-Fi network, the access point) and has it done by passwd, raspi-config
# and mypi-net.

set -euo pipefail

run_dir=${MYPI_RUN_DIR:-/run/mypi}
# The unit the changes of network run in, detached from the session.
switch_unit=mypi-switch

usage() {
  cat <<EOF
Usage: mypi-setup [COMMAND]

Without command, shows a menu of the commands until 'q' is typed.

Commands:
  password      Change the password of the user who ran sudo.
  wifi          Ask for the name and the password of a Wi-Fi network and
                join it instead of serving the access point. When it
                cannot be joined the access point comes back.
  ap-password   Ask for a new password for the access point, and serve the
                access point with it.
  ap            Go back to serving the access point, with its password.
  country       Ask for the country whose Wi-Fi rules apply.
  status        Print the mode, the Wi-Fi interface and the addresses.
  help          Print this help.

wifi, ap-password and ap change what the Wi-Fi interface does: a session
that goes through it is cut. They run in the background, in the systemd
unit $switch_unit; 'journalctl -u $switch_unit' shows what they did.
EOF
}

die() {
  echo "mypi-setup: error: $*" >&2
  exit 1
}

# Asks for a password twice, without showing it, and prints it.
# Usage: ask_password WHAT
ask_password() {
  local first second
  read -r -s -p "$1: " first
  echo >&2
  read -r -s -p "$1, again: " second
  echo >&2
  [ "$first" = "$second" ] || die "the two passwords differ"
  [ "${#first}" -ge 8 ] && [ "${#first}" -le 63 ] ||
    die "a Wi-Fi password has 8 to 63 characters"
  printf '%s\n' "$first"
}

# Writes a password to a file only root can read, and prints its path.
password_file() {
  local file
  mkdir -p "$run_dir"
  chmod 700 "$run_dir"
  file=$(umask 077 && mktemp "$run_dir/password.XXXXXX")
  printf '%s\n' "$1" > "$file"
  printf '%s\n' "$file"
}

# Runs mypi-net detached from the session, which the change may cut.
switch() {
  systemd-run --quiet --collect --unit="$switch_unit" /usr/local/sbin/mypi-net "$@" ||
    die "cannot start the change: another one may still be running (systemctl status $switch_unit)"
}

change_password() {
  [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ] ||
    die "run 'sudo mypi-setup password' as the user whose password changes"
  passwd "$SUDO_USER"
}

join_wifi() {
  local ssid password file seen line
  seen=$(nmcli -t -f SSID device wifi list 2> /dev/null | sort -u | sed '/^$/d' || true)
  if [ -n "$seen" ]; then
    echo "Networks in range:"
    while IFS= read -r line; do
      echo "  $line"
    done <<< "$seen"
  fi
  read -r -p "Name of the Wi-Fi network: " ssid
  [ -n "$ssid" ] || die "the network name is empty"
  [ "${#ssid}" -le 32 ] || die "a network name has at most 32 characters"
  password=$(ask_password "Password of $ssid")
  file=$(password_file "$password")
  switch join "$ssid" "$file"
  cat <<EOF
Joining $ssid in the background. If this session goes through the access
point, it is cut now:
  - when the network is joined, the access point is gone and the system is
    reached on that network, by the address the network gave it or as
    $(hostname).local;
  - when it is not joined after 45 seconds, the access point comes back.
EOF
}

change_ap_password() {
  local password file
  password=$(ask_password "New password of the access point")
  file=$(password_file "$password")
  switch ap "$file"
  echo "The access point starts again with the new password: join it again."
}

back_to_ap() {
  switch ap
  echo "The access point starts again: join it to reach the system."
}

change_country() {
  local country
  read -r -p "Country code, two capital letters (for example FR): " country
  [[ $country =~ ^[A-Z]{2}$ ]] || die "not a country code of two capital letters: $country"
  raspi-config nonint do_wifi_country "$country"
  echo "Wi-Fi country: $country"
}

# Usage: run_command COMMAND
run_command() {
  case "$1" in
    password) change_password ;;
    wifi) join_wifi ;;
    ap-password) change_ap_password ;;
    ap) back_to_ap ;;
    country) change_country ;;
    status) /usr/local/sbin/mypi-net status ;;
  esac
}

menu() {
  local choice
  while true; do
    cat <<EOF

mypi setup
  1) change the password of the user
  2) join a Wi-Fi network
  3) change the password of the access point
  4) go back to the access point
  5) change the Wi-Fi country
  6) show the status
  q) quit
EOF
    read -r -p "Choice: " choice || return 0
    # A mistake in one entry must not close the menu.
    case "$choice" in
      1) (run_command password) || true ;;
      2) (run_command wifi) || true ;;
      3) (run_command ap-password) || true ;;
      4) (run_command ap) || true ;;
      5) (run_command country) || true ;;
      6) (run_command status) || true ;;
      q | Q) return 0 ;;
      *) echo "Not a choice: $choice" ;;
    esac
  done
}

case "${1:-} $#" in
  "help 1" | "-h 1" | "--help 1") usage; exit 0 ;;
esac
[ $# -le 1 ] || { usage >&2; exit 2; }
case "${1:-menu}" in
  menu | password | wifi | ap-password | ap | country | status) ;;
  *) usage >&2; exit 2 ;;
esac
[ "$(id -u)" -eq 0 ] || die "this needs root: run 'sudo mypi-setup'"

if [ $# -eq 0 ]; then
  menu
  exit 0
fi
run_command "$1"
