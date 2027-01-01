#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# The setting that expires the password of the user, from the settings file
# to what the step of the stage runs in the system.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

build_tree=$SCRIPTS_DIR/build-tree.sh
upstream=$TMP_DIR/upstream
tree=$TMP_DIR/tree
conf=$TMP_DIR/image.conf
rootfs=$TMP_DIR/rootfs

make_pi_gen "$upstream" "$TMP_DIR/pi-gen.pin"
mkdir "$rootfs"

assemble() {
  run "$build_tree" --source "$upstream" --tree "$tree" --settings "$conf"
}

# Without the setting the step runs nothing in the system.
printf 'FIRST_USER_NAME=ada\nFIRST_USER_PASS=secret\n' > "$conf"
assemble
assert_status 0 "no setting"
run_stage_step "$tree" 01-user "$rootfs"
assert_status 0 "step without the setting"
assert_no_path "$rootfs/chroot.log" "step without the setting"

printf 'FIRST_USER_PASS=secret\nEXPIRE_FIRST_USER_PASS=0\n' > "$conf"
assemble
assert_status 0 "setting at 0"
run_stage_step "$tree" 01-user "$rootfs"
assert_status 0 "step with the setting at 0"
assert_no_path "$rootfs/chroot.log" "step with the setting at 0"

# With it the password of the user of the settings is expired.
printf 'FIRST_USER_NAME=ada\nFIRST_USER_PASS=secret\nEXPIRE_FIRST_USER_PASS=1\n' > "$conf"
assemble
assert_status 0 "setting"
run_stage_step "$tree" 01-user "$rootfs"
assert_status 0 "step"
assert_eq 'chage --lastday 0 "ada"' "$(cat "$rootfs/chroot.log")" "what runs in the system"

# Without a user name it is the default user of pi-gen.
rm "$rootfs/chroot.log"
printf 'FIRST_USER_PASS=secret\nEXPIRE_FIRST_USER_PASS=1\n' > "$conf"
assemble
run_stage_step "$tree" 01-user "$rootfs"
assert_status 0 "step with the default user"
assert_eq 'chage --lastday 0 "pi"' "$(cat "$rootfs/chroot.log")" "default user"

# A password to change needs a password, and the setting is 0 or 1.
rm -rf "$tree"
echo 'EXPIRE_FIRST_USER_PASS=1' > "$conf"
assemble
assert_status 1 "no password"
assert_contains "EXPIRE_FIRST_USER_PASS=1 needs FIRST_USER_PASS" "no password"
assert_no_path "$tree" "no password: nothing is assembled"

printf 'FIRST_USER_PASS=secret\nEXPIRE_FIRST_USER_PASS=yes\n' > "$conf"
assemble
assert_status 1 "not a flag"
assert_contains "EXPIRE_FIRST_USER_PASS is not 0 or 1: yes" "not a flag"

finish
