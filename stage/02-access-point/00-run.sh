#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Run by pi-gen outside the system being built, whose root is ROOTFS_DIR.
# Installs what makes the system a Wi-Fi access point on its first boot:
# the mypi-net command, the service running it at boot and the name and
# password of the access point. Without AP_PASSWORD it changes nothing.

set -euo pipefail

[ -n "${AP_PASSWORD:-}" ] || exit 0

install -v -m 755 files/mypi-net.sh "${ROOTFS_DIR}/usr/local/sbin/mypi-net"
install -v -m 644 files/mypi-net.service "${ROOTFS_DIR}/etc/systemd/system/mypi-net.service"

# The password of the access point is for root only.
install -v -m 755 -d "${ROOTFS_DIR}/etc/mypi"
(umask 077 && : > "${ROOTFS_DIR}/etc/mypi/ap.conf")
printf 'AP_SSID=%s\nAP_PASSWORD=%s\n' "${AP_SSID:-mypi}" "${AP_PASSWORD}" \
  > "${ROOTFS_DIR}/etc/mypi/ap.conf"

# NetworkManager hands out the addresses of the access point with dnsmasq.
on_chroot <<EOF
apt-get -o Acquire::Retries=3 install --no-install-recommends -y dnsmasq-base
systemctl enable mypi-net.service
EOF
