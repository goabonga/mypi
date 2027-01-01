#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# The Wi-Fi settings, from the settings file to the network configuration
# the step of the stage writes in a directory standing in for the system.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

build_tree=$SCRIPTS_DIR/build-tree.sh
upstream=$TMP_DIR/upstream
tree=$TMP_DIR/tree
conf=$TMP_DIR/image.conf
rootfs=$TMP_DIR/rootfs
network_config=$rootfs/boot/firmware/network-config

make_pi_gen "$upstream" "$TMP_DIR/pi-gen.pin"

assemble() {
  run "$build_tree" --source "$upstream" --tree "$tree" --settings "$conf"
}

# Runs the step of the assembled tree as pi-gen does: from its directory,
# with the configuration in the environment and the root of the system.
run_step() {
  run env -i PATH="$PATH" ROOTFS_DIR="$rootfs" bash -c '
    set -a
    . "$1/config"
    set +a
    cd "$1/stage-mypi/00-wifi" && ./00-run.sh
  ' bash "$tree"
}

# Usage: assert_refused TEXT WHAT, after writing the settings file.
assert_refused() {
  rm -rf "$tree"
  assemble
  assert_status 1 "$2"
  assert_contains "$1" "$2"
  assert_no_path "$tree" "$2: nothing is assembled"
}

mkdir -p "$rootfs/boot/firmware"
echo "# as pi-gen leaves it" > "$network_config"

# Without Wi-Fi settings the step leaves the system alone.
echo 'TARGET_HOSTNAME=attic' > "$conf"
assemble
assert_status 0 "no Wi-Fi settings"
run_step
assert_status 0 "step without Wi-Fi settings"
assert_eq "# as pi-gen leaves it" "$(cat "$network_config")" "step without Wi-Fi settings"

# The network of the settings is the one of the network configuration.
printf 'WPA_COUNTRY=FR\nWIFI_SSID=my-network\nWIFI_PASSWORD=correct horse\n' > "$conf"
assemble
assert_status 0 "Wi-Fi settings"
run_step
assert_status 0 "step"
expected='# Written by the mypi stage: the Wi-Fi network of the settings.
network:
  version: 2
  wifis:
    wlan0:
      dhcp4: true
      optional: true
      regulatory-domain: "FR"
      access-points:
        "my-network":
          password: "correct horse"'
assert_eq "$expected" "$(cat "$network_config")" "network configuration"

# The example names a network too.
run "$build_tree" --source "$upstream" --tree "$tree" --settings "$ROOT_DIR/examples/image.conf"
assert_status 0 "example"
run_step
assert_status 0 "step with the example"
run cat "$network_config"
assert_contains '"my-network":' "example"
assert_contains 'password: "change-me-too"' "example"

# What YAML reads in a double-quoted string is escaped.
# shellcheck disable=SC2016  # the text must reach the file unexpanded
printf 'WPA_COUNTRY=FR\nWIFI_SSID=caf\xc3\xa9 "du" coin\nWIFI_PASSWORD=a\\b"c $HOME #d\n' > "$conf"
assemble
assert_status 0 "special characters"
run_step
assert_status 0 "step with special characters"
run cat "$network_config"
assert_contains '        "café \"du\" coin":' "escaped network name"
# shellcheck disable=SC2016
assert_contains '          password: "a\\b\"c $HOME #d"' "escaped password"

# A system without the boot directory of cloud-init stops the build.
mv "$rootfs/boot/firmware" "$rootfs/boot/elsewhere"
run_step
assert_status 1 "no boot directory"
assert_contains "00-wifi: no $rootfs/boot/firmware" "no boot directory"

# Settings that cannot make a working network are refused.
printf 'WPA_COUNTRY=FR\nWIFI_SSID=my-network\n' > "$conf"
assert_refused "WIFI_SSID needs WIFI_PASSWORD" "no password"

printf 'WPA_COUNTRY=FR\nWIFI_PASSWORD=correct horse\n' > "$conf"
assert_refused "WIFI_PASSWORD needs WIFI_SSID" "no network name"

printf 'WIFI_SSID=my-network\nWIFI_PASSWORD=correct horse\n' > "$conf"
assert_refused "WIFI_SSID needs WPA_COUNTRY" "no country"

printf 'WPA_COUNTRY=FR\nWIFI_SSID=my-network\nWIFI_PASSWORD=short\n' > "$conf"
assert_refused "WIFI_PASSWORD is not a password of 8 to 63 characters" "short password"

printf 'WPA_COUNTRY=FR\nWIFI_SSID=%s\nWIFI_PASSWORD=correct horse\n' \
  "a-network-name-of-more-than-32-characters" > "$conf"
assert_refused "WIFI_SSID is not a network name of 1 to 32 characters" "long network name"

finish
