#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2027 Chris <goabonga@pm.me>
#
# mypi-setup and the changes of network of mypi-net, as the step of the
# stage installs them in a directory standing in for the system, with
# stand-ins for NetworkManager, systemd, passwd and raspi-config.

set -euo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

build_tree=$SCRIPTS_DIR/build-tree.sh
upstream=$TMP_DIR/upstream
tree=$TMP_DIR/tree
conf=$TMP_DIR/image.conf
rootfs=$TMP_DIR/rootfs

make_pi_gen "$upstream" "$TMP_DIR/pi-gen.pin"
mkdir -p "$rootfs/usr/local/sbin" "$rootfs/etc/systemd/system" "$rootfs/etc/profile.d"

# Without the access point the step installs nothing.
echo 'WPA_COUNTRY=FR' > "$conf"
run "$build_tree" --source "$upstream" --tree "$tree" --settings "$conf"
run_stage_step "$tree" 03-setup "$rootfs"
assert_status 0 "step without access point"
assert_no_path "$rootfs/usr/local/sbin/mypi-setup" "step without access point"
assert_no_path "$rootfs/etc/profile.d/mypi-setup.sh" "step without access point"

printf 'WPA_COUNTRY=FR\nAP_PASSWORD=password-1\n' > "$conf"
run "$build_tree" --source "$upstream" --tree "$tree" --settings "$conf"
assert_status 0 "assemble"
run_stage_step "$tree" 02-access-point "$rootfs"
assert_status 0 "step of the access point"
run_stage_step "$tree" 03-setup "$rootfs"
assert_status 0 "step"
checks=$((checks + 1))
[ -x "$rootfs/usr/local/sbin/mypi-setup" ] || fail "mypi-setup is not installed as a command"
assert_file "$rootfs/etc/profile.d/mypi-setup.sh" "login hint"

mypi_net=$rootfs/usr/local/sbin/mypi-net
mypi_setup=$rootfs/usr/local/sbin/mypi-setup
bin=$TMP_DIR/bin
calls=$TMP_DIR/calls
mkdir -p "$bin" "$TMP_DIR/sys/wlan0"
ln -s "$ROOT_DIR/tests/fixtures/nmcli.sh" "$bin/nmcli"
echo "b8:27:eb:12:ab:cd" > "$TMP_DIR/sys/wlan0/address"
# The stand-ins record how they are called; systemd-run also copies the
# password file it is given, which mypi-net would remove.
cat > "$bin/sleep" <<'EOF'
#!/usr/bin/env bash
EOF
cat > "$bin/id" <<'EOF'
#!/usr/bin/env bash
echo "${FAKE_UID:-0}"
EOF
cat > "$bin/hostname" <<'EOF'
#!/usr/bin/env bash
echo attic
EOF
cat > "$bin/passwd" <<'EOF'
#!/usr/bin/env bash
echo "passwd $*" >> "$CALLS"
EOF
cat > "$bin/raspi-config" <<'EOF'
#!/usr/bin/env bash
echo "raspi-config $*" >> "$CALLS"
EOF
cat > "$bin/systemd-run" <<'EOF'
#!/usr/bin/env bash
[ "${FAIL_SYSTEMD_RUN:-0}" = 0 ] || exit 1
echo "systemd-run $*" >> "$CALLS"
for argument in "$@"; do
  case "$argument" in
    */password.*) echo "password file: $(stat -c %a "$argument") $(cat "$argument")" >> "$CALLS" ;;
  esac
done
EOF
chmod +x "$bin/sleep" "$bin/id" "$bin/hostname" "$bin/passwd" "$bin/raspi-config" "$bin/systemd-run"
export CALLS=$calls NM_STATE=$TMP_DIR/nm
export MYPI_CONF_DIR=$rootfs/etc/mypi MYPI_SYS_NET=$TMP_DIR/sys MYPI_RUN_DIR=$TMP_DIR/run

# Usage: setup INPUT [ARGUMENT...], with INPUT what is typed.
setup() {
  local input=$1
  shift
  : > "$calls"
  status=0
  output=$(printf '%b' "$input" | env PATH="$bin:$PATH" SUDO_USER=ada "$mypi_setup" "$@" 2>&1) || status=$?
}

net() {
  run env PATH="$bin:$PATH" "$mypi_net" "$@"
}

reset_nm() {
  rm -rf "$NM_STATE" "$MYPI_CONF_DIR/mode"
  mkdir -p "$NM_STATE/profiles"
  echo wlan0 > "$NM_STATE/devices"
  : > "$NM_STATE/active"
}

# Writes a password file as mypi-setup does and prints its path.
password_file() {
  printf '%s\n' "$1" > "$TMP_DIR/password"
  printf '%s\n' "$TMP_DIR/password"
}

reset_nm

# The command line.
setup "" help
assert_status 0 "help"
assert_contains "Usage: mypi-setup [COMMAND]" "help"

setup "" bogus
assert_status 2 "unknown command"
setup "" wifi extra
assert_status 2 "too many arguments"

FAKE_UID=1000 setup "" status
assert_status 1 "not root"
assert_contains "this needs root: run 'sudo mypi-setup'" "not root"

# The password of the user who ran sudo.
setup "" password
assert_status 0 "password"
assert_eq "passwd ada" "$(cat "$calls")" "password"

# A Wi-Fi network is joined in the background, its password in a private file.
echo home > "$NM_STATE/scan"
setup 'home\ncorrect horse\ncorrect horse\n' wifi
assert_status 0 "wifi"
assert_contains "Networks in range:" "wifi"
assert_contains "  home" "wifi"
assert_contains "Joining home in the background" "wifi"
assert_contains "attic.local" "wifi"
run cat "$calls"
assert_contains "systemd-run --quiet --collect --unit=mypi-switch /usr/local/sbin/mypi-net join home $MYPI_RUN_DIR/password." "wifi: what runs"
assert_contains "password file: 600 correct horse" "wifi: password file"
assert_eq 700 "$(stat -c %a "$MYPI_RUN_DIR")" "wifi: directory of the password file"

setup 'home\ncorrect horse\ncorrect horze\n' wifi
assert_status 1 "wifi: passwords that differ"
assert_contains "the two passwords differ" "wifi: passwords that differ"
assert_eq "" "$(cat "$calls")" "wifi: passwords that differ: nothing runs"

setup 'home\nshort\nshort\n' wifi
assert_status 1 "wifi: short password"
assert_contains "8 to 63 characters" "wifi: short password"

setup '\n' wifi
assert_status 1 "wifi: no name"
assert_contains "the network name is empty" "wifi: no name"

FAIL_SYSTEMD_RUN=1 setup 'home\ncorrect horse\ncorrect horse\n' wifi
assert_status 1 "wifi: a change already running"
assert_contains "another one may still be running" "wifi: a change already running"

# The access point, with a new password or as it is.
setup 'new password\nnew password\n' ap-password
assert_status 0 "ap-password"
run cat "$calls"
assert_contains "/usr/local/sbin/mypi-net ap $MYPI_RUN_DIR/password." "ap-password: what runs"
assert_contains "password file: 600 new password" "ap-password: password file"

setup "" ap
assert_status 0 "ap"
assert_eq "systemd-run --quiet --collect --unit=mypi-switch /usr/local/sbin/mypi-net ap" "$(cat "$calls")" "ap: what runs"

# The Wi-Fi country.
setup 'DE\n' country
assert_status 0 "country"
assert_eq "raspi-config nonint do_wifi_country DE" "$(cat "$calls")" "country"
setup 'germany\n' country
assert_status 1 "country: not a code"
assert_eq "" "$(cat "$calls")" "country: not a code: nothing runs"

# The menu runs the commands until q, and survives a mistake.
setup '1\n9\n5\nfr\n5\nFR\nq\n'
assert_status 0 "menu"
assert_contains "Not a choice: 9" "menu"
assert_contains "not a country code" "menu: a mistake"
assert_eq $'passwd ada\nraspi-config nonint do_wifi_country FR' "$(cat "$calls")" "menu: what runs"

# The login hint, while the system serves its access point.
hint=$rootfs/etc/profile.d/mypi-setup.sh
sed "s|/etc/mypi/mode|$MYPI_CONF_DIR/mode|" "$hint" > "$TMP_DIR/hint.sh"
run sh "$TMP_DIR/hint.sh"
assert_contains "Run 'sudo mypi-setup'" "hint in the access point mode"
echo client > "$MYPI_CONF_DIR/mode"
run sh "$TMP_DIR/hint.sh"
assert_eq "" "$output" "no hint in the client mode"

# mypi-net join: a network that is joined replaces the access point.
reset_nm
net boot
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "before the join"
net join home "$(password_file "correct horse")"
assert_status 0 "join"
assert_contains "Wi-Fi network joined: home" "join"
assert_eq mypi-wifi "$(cat "$NM_STATE/active")" "join: active profile"
assert_eq client "$(cat "$MYPI_CONF_DIR/mode")" "join: mode"
assert_no_path "$TMP_DIR/password" "join: the password file is removed"
assert_no_path "$NM_STATE/profiles/mypi-wifi-new" "join: no profile left over"
profile=$(tr '\n' ' ' < "$NM_STATE/profiles/mypi-wifi")
for setting in "ifname wlan0" "connection.autoconnect yes" "ssid home" \
  "wifi-sec.key-mgmt wpa-psk" "wifi-sec.psk correct horse"; do
  checks=$((checks + 1))
  [[ $profile == *"$setting "* ]] || fail "profile of the network: no '$setting' in: $profile"
done

# Another network that cannot be joined leaves the system on the first one.
echo mypi-wifi-new > "$NM_STATE/fail-up"
net join office "$(password_file "other password")"
assert_status 1 "join that fails in the client mode"
assert_contains "cannot join the Wi-Fi network office" "join that fails in the client mode"
assert_contains "back on the previous Wi-Fi network" "join that fails in the client mode"
assert_eq mypi-wifi "$(cat "$NM_STATE/active")" "join that fails in the client mode: active profile"
assert_eq client "$(cat "$MYPI_CONF_DIR/mode")" "join that fails in the client mode: mode"
run grep -c " ssid home " <<< "$(tr '\n' ' ' < "$NM_STATE/profiles/mypi-wifi")"
assert_eq 1 "$output" "join that fails in the client mode: the first network is kept"
assert_no_path "$NM_STATE/profiles/mypi-wifi-new" "join that fails: no profile left over"

# A network joined after another replaces it.
: > "$NM_STATE/fail-up"
net join office "$(password_file "other password")"
assert_status 0 "second join"
run grep -c " ssid office " <<< "$(tr '\n' ' ' < "$NM_STATE/profiles/mypi-wifi")"
assert_eq 1 "$output" "second join: the profile is the new network"

# From the access point, a network that cannot be joined brings it back.
reset_nm
net boot
echo mypi-wifi-new > "$NM_STATE/fail-up"
net join home "$(password_file "correct horse")"
assert_status 1 "join that fails from the access point"
assert_contains "access point started" "join that fails from the access point"
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "join that fails from the access point: active profile"
assert_no_path "$MYPI_CONF_DIR/mode" "join that fails from the access point: mode"
assert_no_path "$NM_STATE/profiles/mypi-wifi" "join that fails from the access point: no network kept"

net join home "$TMP_DIR/missing"
assert_status 1 "join without password file"
assert_contains "password file not found" "join without password file"

net join home "$(password_file "short")"
assert_status 1 "join with a short password"
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "join with a short password: nothing changes"

# mypi-net ap: back to the access point, the network kept but not joined.
reset_nm
net join home "$(password_file "correct horse")"
assert_status 0 "join before going back"
net ap
assert_status 0 "ap"
assert_eq mypi-ap "$(cat "$NM_STATE/active")" "ap: active profile"
assert_eq ap "$(cat "$MYPI_CONF_DIR/mode")" "ap: mode"
run tail -n 2 "$NM_STATE/profiles/mypi-wifi"
assert_eq $'connection.autoconnect\nno' "$output" "ap: the network no longer joins by itself"

# With a password file the access point starts again with that password.
net ap "$(password_file "new password")"
assert_status 0 "ap with a password"
assert_contains "password of the access point changed" "ap with a password"
run tail -n 2 "$NM_STATE/profiles/mypi-ap"
assert_eq $'wifi-sec.psk\nnew password' "$output" "ap with a password: profile"
assert_no_path "$TMP_DIR/password" "ap with a password: the file is removed"
run grep -c "^connection down mypi-ap" "$NM_STATE/log"
assert_eq 2 "$output" "ap: the access point is started again"

finish
