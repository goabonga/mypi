#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# Run by pi-gen before the steps of the stage: starts the root file system
# of the stage as a copy of the one the previous stage left.

set -e

if [ ! -d "${ROOTFS_DIR}" ]; then
  copy_previous
fi
