#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Installed as /etc/profile.d/mypi-setup.sh and read by the login shells,
# which may not be bash: it keeps to what every sh understands. Tells about
# mypi-setup as long as the system serves its access point.

mypi_mode=ap
if [ -r /etc/mypi/mode ]; then
  mypi_mode=$(cat /etc/mypi/mode)
fi
if [ "$mypi_mode" != client ]; then
  echo "This system serves its own Wi-Fi access point. Run 'sudo mypi-setup' to"
  echo "change your password, join a Wi-Fi network or change the access point."
fi
unset mypi_mode
