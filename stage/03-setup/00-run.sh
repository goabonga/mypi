#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Run by pi-gen outside the system being built, whose root is ROOTFS_DIR.
# Installs the mypi-setup command, which changes what a system serving its
# access point starts with, and the line telling about it at login. It goes
# with the access point: without AP_PASSWORD it changes nothing.

set -euo pipefail

[ -n "${AP_PASSWORD:-}" ] || exit 0

install -v -m 755 files/mypi-setup.sh "${ROOTFS_DIR}/usr/local/sbin/mypi-setup"
install -v -m 644 files/mypi-setup-hint.sh "${ROOTFS_DIR}/etc/profile.d/mypi-setup.sh"
