#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# The access point: its settings, what the step of the stage installs in a
# directory standing in for the system, and what mypi-net asks of a
# stand-in for NetworkManager at boot.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

build_tree=$SCRIPTS_DIR/build-tree.sh
upstream=$TMP_DIR/upstream
tree=$TMP_DIR/tree
conf=$TMP_DIR/image.conf
rootfs=$TMP_DIR/rootfs

make_pi_gen "$upstream" "$TMP_DIR/pi-gen.pin"
mkdir -p "$rootfs/usr/local/sbin" "$rootfs/etc/systemd/system"

assemble() {
  run "$build_tree" --source "$upstream" --tree "$tree" --settings "$conf"
}

# Usage: assert_refused TEXT WHAT, after writing the settings file.
assert_refused() {
  rm -rf "$tree"
  assemble
  assert_status 1 "$2"
  assert_contains "$1" "$2"
  assert_no_path "$tree" "$2: nothing is assembled"
}

# Without the password of the access point the step leaves the system alone.
echo 'WPA_COUNTRY=FR' > "$conf"
assemble
assert_status 0 "no access point settings"
run_stage_step "$tree" 02-access-point "$rootfs"
assert_status 0 "step without settings"
assert_no_path "$rootfs/usr/local/sbin/mypi-net" "step without settings"
assert_no_path "$rootfs/etc/mypi" "step without settings"
assert_no_path "$rootfs/chroot.log" "step without settings"

# With it the step installs the command, the service and the settings.
printf 'WPA_COUNTRY=FR\nAP_PASSWORD=pass=word 1\n' > "$conf"
assemble
assert_status 0 "access point settings"
run_stage_step "$tree" 02-access-point "$rootfs"
assert_status 0 "step"
checks=$((checks + 1))
[ -x "$rootfs/usr/local/sbin/mypi-net" ] || fail "mypi-net is not installed as a command"
assert_file "$rootfs/etc/systemd/system/mypi-net.service" "service"
assert_eq $'AP_SSID=mypi\nAP_PASSWORD=pass=word 1' "$(cat "$rootfs/etc/mypi/ap.conf")" "settings of the access point"
assert_eq 600 "$(stat -c %a "$rootfs/etc/mypi/ap.conf")" "the settings of the access point are private"
run cat "$rootfs/chroot.log"
assert_contains "install --no-install-recommends -y dnsmasq-base" "what runs in the system"
assert_contains "systemctl enable mypi-net.service" "what runs in the system"
run grep -c "ExecStart=/usr/local/sbin/mypi-net boot" "$rootfs/etc/systemd/system/mypi-net.service"
assert_eq 1 "$output" "the service runs the installed command"

printf 'WPA_COUNTRY=FR\nAP_PASSWORD=password-1\nAP_SSID=attic\n' > "$conf"
assemble
run_stage_step "$tree" 02-access-point "$rootfs"
assert_status 0 "step with a name"
assert_eq $'AP_SSID=attic\nAP_PASSWORD=password-1' "$(cat "$rootfs/etc/mypi/ap.conf")" "name of the access point"

# Settings that cannot make a working access point are refused.
echo 'AP_PASSWORD=password-1' > "$conf"
assert_refused "AP_PASSWORD needs WPA_COUNTRY" "no country"

printf 'WPA_COUNTRY=FR\nAP_PASSWORD=short\n' > "$conf"
assert_refused "AP_PASSWORD is not a password of 8 to 63 characters" "short password"

printf 'WPA_COUNTRY=FR\nAP_SSID=attic\n' > "$conf"
assert_refused "AP_SSID needs AP_PASSWORD" "name without password"

printf 'WPA_COUNTRY=FR\nAP_PASSWORD=password-1\nAP_SSID=my attic\n' > "$conf"
assert_refused "AP_SSID is not a name of 1 to 27 letters" "name with a blank"

printf 'WPA_COUNTRY=FR\nAP_PASSWORD=password-1\nWIFI_SSID=home\nWIFI_PASSWORD=password-2\n' > "$conf"
assert_refused "AP_PASSWORD and WIFI_SSID cannot both be set" "access point and Wi-Fi network"

# mypi-net runs as installed, with stand-ins for nmcli and sleep and the
# configuration the step wrote.
mypi_net=$rootfs/usr/local/sbin/mypi-net
bin=$TMP_DIR/bin
mkdir -p "$bin" "$TMP_DIR/sys/wlan0"
ln -s "$ROOT_DIR/tests/fixtures/nmcli.sh" "$bin/nmcli"
printf '#!/usr/bin/env bash\n' > "$bin/sleep"
chmod +x "$bin/sleep"
echo "b8:27:eb:12:ab:cd" > "$TMP_DIR/sys/wlan0/address"
export NM_STATE=$TMP_DIR/nm
export MYPI_CONF_DIR=$rootfs/etc/mypi MYPI_SYS_NET=$TMP_DIR/sys

net() {
  run env PATH="$bin:$PATH" "$mypi_net" "$@"
}

# Starts again from a NetworkManager that knows the Wi-Fi interface only.
reset_nm() {
  rm -rf "$NM_STATE"
  mkdir -p "$NM_STATE/profiles"
  echo wlan0 > "$NM_STATE/devices"
  : > "$NM_STATE/active"
}

net help
assert_status 0 "help"
assert_contains "Usage: mypi-net COMMAND" "help"

net
assert_status 2 "no command"
net bogus
assert_status 2 "unknown command"

# The first boot creates the access point and starts it.
reset_nm
net boot
assert_status 0 "first boot"
assert_contains "access point profile created: attic-ABCD" "first boot"
assert_contains "access point started" "first boot"
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "first boot: active profile"
profile=$(tr '\n' ' ' < "$NM_STATE/profiles/mypi-ap")
checks=$((checks + 1))
[[ $profile == *"ifname wlan0 con-name mypi-ap connection.autoconnect no ssid attic-ABCD "* ]] ||
  fail "profile of the access point: $profile"
for setting in "802-11-wireless.mode ap" "ipv4.method shared" "ipv4.addresses 10.42.0.1/24" \
  "wifi-sec.key-mgmt wpa-psk" "wifi-sec.psk password-1"; do
  checks=$((checks + 1))
  [[ $profile == *" $setting "* ]] || fail "profile of the access point: no '$setting' in: $profile"
done

# The next boots start the profile as it is: NetworkManager owns it.
echo "wifi-sec.psk changed-since" >> "$NM_STATE/profiles/mypi-ap"
: > "$NM_STATE/active"
net boot
assert_status 0 "second boot"
assert_not_contains "profile created" "second boot"
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "second boot: active profile"
run grep -c "^connection add" "$NM_STATE/log"
assert_eq 1 "$output" "the profile is created once"

# In the client mode a joined network leaves the access point down.
reset_nm
echo client > "$MYPI_CONF_DIR/mode"
touch "$NM_STATE/profiles/mypi-wifi"
echo mypi-wifi > "$NM_STATE/active"
net boot
assert_status 0 "client boot"
assert_contains "Wi-Fi network joined" "client boot"
assert_eq mypi-wifi "$(cat "$NM_STATE/active")" "client boot: active profile"
assert_no_path "$NM_STATE/profiles/mypi-ap" "client boot: no access point"

# A network that is not joined in time brings the access point back.
: > "$NM_STATE/active"
MYPI_WAIT_CLIENT=3 net boot
assert_status 0 "client boot without network"
assert_contains "not joined after 3 seconds: falling back to the access point" "client boot without network"
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "client boot without network: active profile"
assert_eq client "$(cat "$MYPI_CONF_DIR/mode")" "the fallback keeps the mode"

# The client mode without a network to join is the access point mode.
reset_nm
net boot
assert_status 0 "client mode without profile"
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "client mode without profile"
rm "$MYPI_CONF_DIR/mode"

# A system without Wi-Fi interface boots all the same.
reset_nm
: > "$NM_STATE/devices"
MYPI_WAIT_DEVICE=2 net boot
assert_status 0 "no interface"
assert_contains "no Wi-Fi interface wlan0 after 2 seconds" "no interface"
assert_no_path "$NM_STATE/profiles/mypi-ap" "no interface"

# An access point that cannot start fails the service.
reset_nm
echo mypi-ap > "$NM_STATE/fail-up"
net boot
assert_status 1 "access point that cannot start"
assert_contains "cannot start the access point" "access point that cannot start"

reset_nm
net status
assert_status 0 "status"
assert_contains "mode: ap" "status"
assert_contains "GENERAL.STATE:30 (disconnected)" "status"

finish
