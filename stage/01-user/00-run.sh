#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Run by pi-gen outside the system being built. Marks the password of the
# user as expired, so that the first login has to change it: an image made
# for others carries a password everyone knows. Without
# EXPIRE_FIRST_USER_PASS=1 it changes nothing.

set -euo pipefail

[ "${EXPIRE_FIRST_USER_PASS:-0}" = 1 ] || exit 0

on_chroot <<EOF
chage --lastday 0 "${FIRST_USER_NAME}"
EOF
