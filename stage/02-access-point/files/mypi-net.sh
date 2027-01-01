#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Runs on the Raspberry Pi, as root, installed as /usr/local/sbin/mypi-net.
# Keeps the system reachable over its Wi-Fi interface: as an access point,
# or as a client of a Wi-Fi network with the access point as a fallback.
# NetworkManager does the work; this script only tells it what to bring up.

set -euo pipefail

conf_dir=${MYPI_CONF_DIR:-/etc/mypi}
iface=${MYPI_WIFI_IFACE:-wlan0}
sys_net=${MYPI_SYS_NET:-/sys/class/net}
# Seconds to wait for the interface at boot, and for a Wi-Fi network.
wait_device=${MYPI_WAIT_DEVICE:-30}
wait_client=${MYPI_WAIT_CLIENT:-60}
# The NetworkManager profiles of the access point and of the Wi-Fi network.
ap_profile=mypi-ap
wifi_profile=mypi-wifi
# The address of the system on the network of its access point.
ap_address=10.42.0.1/24

usage() {
  cat <<EOF
Usage: mypi-net COMMAND

Commands:
  boot      Run at boot by mypi-net.service. In the 'ap' mode, start the
            access point. In the 'client' mode, wait for NetworkManager to
            join the Wi-Fi network, and start the access point when it has
            not after $wait_client seconds.
  status    Print the mode, the state of the Wi-Fi interface and the
            addresses of the system.
  help      Print this help.

The mode is the content of $conf_dir/mode, 'ap' when the file is missing.
The access point is the NetworkManager profile '$ap_profile', created from
$conf_dir/ap.conf the first time it is needed: its name is the AP_SSID of
that file followed by the last four digits of the address of the Wi-Fi
interface, and the system has the address ${ap_address%/*} on its network.
EOF
}

die() {
  echo "mypi-net: error: $*" >&2
  exit 1
}

mode() {
  local mode=ap
  [ ! -f "$conf_dir/mode" ] || mode=$(cat "$conf_dir/mode")
  [ "$mode" = client ] || mode=ap
  printf '%s\n' "$mode"
}

profile_exists() {
  grep -Fxq "$1" <<< "$(nmcli -t -f NAME connection show)"
}

# Waits for NetworkManager to know the Wi-Fi interface.
device_ready() {
  local elapsed=0
  until grep -Fxq "$iface" <<< "$(nmcli -t -f DEVICE device status 2> /dev/null || true)"; do
    [ "$elapsed" -lt "$wait_device" ] || return 1
    sleep 1
    elapsed=$((elapsed + 1))
  done
}

# Prints the value of a key of ap.conf.
ap_setting() {
  local key value
  [ -f "$conf_dir/ap.conf" ] || die "$conf_dir/ap.conf not found"
  while IFS='=' read -r key value; do
    if [ "$key" = "$1" ]; then
      printf '%s\n' "$value"
      return 0
    fi
  done < "$conf_dir/ap.conf"
  die "$conf_dir/ap.conf: $1 is not set"
}

# Prints the name of the access point: two systems made from the same image
# must not share it.
ap_ssid() {
  local prefix address
  prefix=$(ap_setting AP_SSID)
  address=$(cat "$sys_net/$iface/address") || die "no address for $iface"
  address=${address//:/}
  address=${address: -4}
  printf '%s-%s\n' "$prefix" "${address^^}"
}

ensure_ap_profile() {
  local ssid password
  ! profile_exists "$ap_profile" || return 0
  ssid=$(ap_ssid)
  password=$(ap_setting AP_PASSWORD)
  # WPA2 with CCMP and no management frame protection is what the Wi-Fi
  # chip of the Raspberry Pi serves reliably as an access point. The
  # 'shared' method makes NetworkManager hand out addresses on the network.
  nmcli connection add type wifi ifname "$iface" con-name "$ap_profile" \
    connection.autoconnect no ssid "$ssid" \
    802-11-wireless.mode ap 802-11-wireless.band bg \
    ipv4.method shared ipv4.addresses "$ap_address" ipv6.method disabled \
    wifi-sec.key-mgmt wpa-psk wifi-sec.proto rsn wifi-sec.pairwise ccmp \
    wifi-sec.group ccmp wifi-sec.pmf disable wifi-sec.psk "$password" > /dev/null ||
    die "cannot create the access point profile"
  echo "access point profile created: $ssid"
}

ap_up() {
  ensure_ap_profile
  nmcli connection up "$ap_profile" > /dev/null || die "cannot start the access point"
  echo "access point started"
}

# Tells whether the interface is connected to something else than the
# access point.
client_connected() {
  local state connection
  state=$(nmcli -g GENERAL.STATE device show "$iface" 2> /dev/null) || return 1
  connection=$(nmcli -g GENERAL.CONNECTION device show "$iface" 2> /dev/null) || return 1
  [[ $state == 100* ]] && [ "$connection" != "$ap_profile" ]
}

boot() {
  local elapsed=0
  if ! device_ready; then
    echo "no Wi-Fi interface $iface after $wait_device seconds: nothing to do"
    return 0
  fi
  if [ "$(mode)" = client ] && profile_exists "$wifi_profile"; then
    until client_connected; do
      if [ "$elapsed" -ge "$wait_client" ]; then
        echo "Wi-Fi network not joined after $wait_client seconds: falling back to the access point"
        ap_up
        return 0
      fi
      sleep 1
      elapsed=$((elapsed + 1))
    done
    echo "Wi-Fi network joined"
    return 0
  fi
  ap_up
}

status() {
  echo "mode: $(mode)"
  nmcli -t -f GENERAL.STATE,GENERAL.CONNECTION,IP4.ADDRESS device show "$iface" 2> /dev/null ||
    echo "no Wi-Fi interface $iface"
  echo "addresses: $(hostname -I 2> /dev/null || true)"
}

[ $# -eq 1 ] || { usage >&2; exit 2; }
case "$1" in
  boot) boot ;;
  status) status ;;
  help | -h | --help) usage ;;
  *) usage >&2; exit 2 ;;
esac
