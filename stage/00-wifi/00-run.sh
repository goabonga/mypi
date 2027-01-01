#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Run by pi-gen outside the system being built, whose root is ROOTFS_DIR.
# Writes the network configuration cloud-init applies on the first boot, so
# that the system joins the Wi-Fi network of the settings. Without
# WIFI_SSID it changes nothing.

set -euo pipefail

[ -n "${WIFI_SSID:-}" ] || exit 0

boot_dir=${ROOTFS_DIR}/boot/firmware
[ -d "$boot_dir" ] || { echo "00-wifi: no $boot_dir in the system" >&2; exit 1; }

# Prints a text as a YAML double-quoted string.
yaml_string() {
  local text=$1
  text=${text//\\/\\\\}
  text=${text//\"/\\\"}
  printf '"%s"' "$text"
}

{
  echo "# Written by the mypi stage: the Wi-Fi network of the settings."
  echo "network:"
  echo "  version: 2"
  echo "  wifis:"
  echo "    wlan0:"
  echo "      dhcp4: true"
  echo "      optional: true"
  if [ -n "${WPA_COUNTRY:-}" ]; then
    echo "      regulatory-domain: $(yaml_string "$WPA_COUNTRY")"
  fi
  echo "      access-points:"
  echo "        $(yaml_string "$WIFI_SSID"):"
  echo "          password: $(yaml_string "${WIFI_PASSWORD:-}")"
} > "$boot_dir/network-config"
