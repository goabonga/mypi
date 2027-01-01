# mypi

Build a Raspberry Pi OS Lite image for the Raspberry Pi 3 Model B+ with pi-gen.

## Overview

```bash
cp examples/image.conf image.conf     # the settings of the image, to change
make image                            # fetch pi-gen, assemble the tree, build the image
```

| Step | Script | Output |
| --- | --- | --- |
| pi-gen | `scripts/fetch-pi-gen.sh` | `build/pi-gen-src/` |
| tree | `scripts/build-tree.sh` | `build/pi-gen/` |
| image | `scripts/build-image.sh` | `out/*.img.xz` |

The image is Raspberry Pi OS Lite, 64 bit, on Debian trixie: no desktop.
The Raspberry Pi 3 Model B+ has a 64 bit processor and runs it. There are
two ways to get one:

- the [released image](#released-image), the same for everyone, which
  serves a Wi-Fi [access point](#access-point) on its first boot and is
  then set up over SSH with [`mypi-setup`](#setup);
- an image built here with the [settings](#settings) of `image.conf` (the
  host name, the user, its SSH key, the locale), which joins a
  [Wi-Fi](#wi-fi) network on its first boot.

Every script has `--help` and `--version`; `make clean` removes `build/`
and `out/`.

## Released image

Every [release](https://github.com/goabonga/mypi/releases) carries an
image, `mypi-vX.Y.Z.img.xz`, and its SHA-256 checksum, built by the
`release` workflow on an arm64 runner of GitHub with the settings of
[`release.conf`](release.conf). The image is the same for everyone, so
nothing in it is a secret:

| Setting | Value |
| --- | --- |
| host name | `mypi` |
| user | `mypi`, kept as it is, password `mypi-setup`, to change at the first login |
| SSH | started, with passwords |
| Wi-Fi country | `FR` |
| access point | `mypi-XXXX`, password `mypi-setup` |

To use it:

1. Write the image to an SD card and boot the Raspberry Pi with it. The
   first boot takes a few minutes.
2. Join the Wi-Fi network `mypi-XXXX` with the password `mypi-setup`.
3. Run `ssh mypi@10.42.0.1`, with the password `mypi-setup`: the system
   has it changed, and closes the session.
4. Run `ssh mypi@10.42.0.1` again, with the new password, then
   `sudo mypi-setup` to join a Wi-Fi network or to change the password of
   the access point: see [Setup](#setup).

Until steps 3 and 4 are done, anyone in range of the access point, or on
the network the Raspberry Pi is wired to, can log in with the passwords
above: do them right after the first boot.

`scripts/build-tree.sh --settings release.conf` assembles the tree of
that image, to build it elsewhere than on GitHub.

## Requirements

| Tool | Needed for |
| --- | --- |
| `bash`, `make`, GNU coreutils and findutils | every script |
| `git` | checking out pi-gen |
| `docker`, or another engine with the same command line | building the image; the build itself runs in a Debian container, so the system can be any Linux |
| `sudo` | used by the `build-docker.sh` of pi-gen when the container engine needs root |
| `shellcheck` | `make lint` |

## pi-gen

The image is built with [pi-gen](https://github.com/RPi-Distro/pi-gen), the
tool that builds the Raspberry Pi OS images. pi-gen is not copied here:
[`pi-gen.pin`](pi-gen.pin) names its repository and the commit to build
with, as two `KEY=value` lines.

| Key | Value |
| --- | --- |
| `PI_GEN_REPOSITORY` | the address of the git repository |
| `PI_GEN_COMMIT` | the full identifier (40 hexadecimal digits) of the commit |

The pinned commit is on the `arm64` branch of pi-gen, which builds the 64
bit images. To build with another pi-gen, change the commit.

```bash
scripts/fetch-pi-gen.sh               # check out the pinned commit in build/pi-gen-src
scripts/fetch-pi-gen.sh --print       # print the pinned repository and commit
scripts/fetch-pi-gen.sh --pin FILE --dir DIR
scripts/fetch-pi-gen.sh --help
scripts/fetch-pi-gen.sh --version
make fetch                            # same as the first, options in FETCH_ARGS
```

`fetch-pi-gen.sh` downloads the pinned commit alone, without the rest of
the history, and checks it out in `build/pi-gen-src`. A checkout already at
the pinned commit is not downloaded again. In both cases the checkout is
put back to the commit: the files changed in it are restored and the files
that are not part of the commit are removed. `--pin FILE`, or the `PIN_FILE`
environment variable, reads another pin file; `--dir DIR`, or
`PI_GEN_SRC_DIR`, checks out elsewhere.

The script fails, with the file name and the line number, on a line of the
pin file that is not `KEY=value`, on an unknown key and on a key set twice;
it also fails when the commit is not a full identifier, when the commit
cannot be fetched, and when the directory is neither empty nor a checkout
it made, which it then leaves alone. It needs `git`.

## Tree

```bash
scripts/build-tree.sh                 # assemble build/pi-gen from build/pi-gen-src
scripts/build-tree.sh --source DIR --stage DIR --tree DIR
scripts/build-tree.sh --help
scripts/build-tree.sh --version
make tree                             # fetch, then assemble; options in TREE_ARGS
```

pi-gen builds from its own directory, so `build-tree.sh` assembles one: the
tree `build/pi-gen`, a copy of the checkout without its git history, with
these changes. The checkout itself is never changed.

| Change | Why |
| --- | --- |
| the directory [`stage`](stage) is added as `stage-mypi` | the stage of this repository, run after the stages of pi-gen |
| `stage2/EXPORT_IMAGE` is removed | one image is made, of the system as `stage-mypi` leaves it, and none of the system as `stage2` leaves it |
| the file `config` is written | the configuration pi-gen reads |
| the file `.mypi-tree` is written | it marks the tree and holds the pi-gen commit it was copied from |

The configuration sets three variables of pi-gen:

| Variable | Value | Meaning |
| --- | --- | --- |
| `IMG_NAME` | `mypi` | the name of the image |
| `STAGE_LIST` | `stage0 stage1 stage2 stage-mypi` | the stages to run: those of Raspberry Pi OS Lite, then the stage of this repository |
| `DEPLOY_COMPRESSION` | `xz` | the image is compressed with xz |

The stage starts from the system `stage2` leaves, which is Raspberry Pi OS
Lite, runs its steps and makes the image of the result. Each step is
described with the settings it reads, and changes nothing without them.

The tree is emptied and assembled again at every run: never edit it.
`--source DIR` (or the `PI_GEN_SRC_DIR` environment variable), `--stage
DIR` (`STAGE_SRC_DIR`) and `--tree DIR` (`TREE_DIR`) name other
directories.

The script fails when the source is not a pi-gen checkout, when the stage
has no `prerun.sh`, when pi-gen has no `stage2/EXPORT_IMAGE`, and when the
tree is neither empty nor a tree it assembled, which it then leaves alone.

## Settings

What belongs to one machine and one person is not in the repository: it is
read from a settings file, `image.conf` at the root of the repository,
which git ignores. [`examples/image.conf`](examples/image.conf) is a
settings file for an image used without screen nor keyboard, whose user
logs in over SSH with its key only:

```bash
cp examples/image.conf image.conf     # then change the values
scripts/build-tree.sh                 # reads image.conf when it exists
scripts/build-tree.sh --settings FILE # reads another file
```

Each line is `KEY=value`. Blank lines and the lines starting with `#` are
ignored. The value runs from the `=` to the end of the line, without the
blanks around it, and is taken as it is: no quotes, and nothing in it is
expanded or run. The keys are variables of pi-gen, written to its
configuration after the three of the [tree](#tree):

| Key | Value |
| --- | --- |
| `TARGET_HOSTNAME` | the host name |
| `FIRST_USER_NAME` | the name of the user: a small letter, then small letters, digits, `-` or `_` |
| `FIRST_USER_PASS` | the password of the user |
| `DISABLE_FIRST_BOOT_USER_RENAME` | `1` keeps the user as it is; otherwise the first boot asks for a user on the console. Needs `FIRST_USER_PASS` |
| `PASSWORDLESS_SUDO` | `1` lets the user run `sudo` without its password |
| `ENABLE_SSH` | `1` starts the SSH server |
| `PUBKEY_SSH_FIRST_USER` | the public key the user logs in with over SSH: the content of the key file, not its path |
| `PUBKEY_ONLY_SSH` | `1` refuses the passwords over SSH. Needs `PUBKEY_SSH_FIRST_USER` |
| `LOCALE_DEFAULT` | the locale, for example `fr_FR.UTF-8` |
| `KEYBOARD_KEYMAP` | the keyboard map, for example `fr` |
| `KEYBOARD_LAYOUT` | the keyboard layout, for example `French` |
| `TIMEZONE_DEFAULT` | the time zone, for example `Europe/Paris` |
| `WPA_COUNTRY` | the country whose Wi-Fi rules apply, as two capital letters; it unblocks the Wi-Fi |

A key left out keeps the default of pi-gen, and without settings file the
image is the one pi-gen makes by default: its first boot asks for a user
on the console, and the SSH server is not started.

`--settings FILE`, or the `SETTINGS_FILE` environment variable, names the
file. The script fails, before it touches the tree, when the named file is
missing, on a line that is not `KEY=value`, on a key that is not in the
table, on a key set twice, on a value that is not of the kind the table
gives, and on the two combinations pi-gen refuses: the user kept without
password, and the passwords refused over SSH without a public key.

The settings file and the `config` file of the tree hold the passwords as
they are written: only its owner can read `config`, and `image.conf` is yours
to protect.

## Wi-Fi

Two more keys of the [settings file](#settings) name the Wi-Fi network the
system joins on its first boot. They are set together, and need
`WPA_COUNTRY`:

| Key | Value |
| --- | --- |
| `WIFI_SSID` | the name of the network, of 1 to 32 characters |
| `WIFI_PASSWORD` | its password, of 8 to 63 characters |

`build-tree.sh` writes them to the configuration for the step
[`stage/00-wifi`](stage/00-wifi/00-run.sh) of the stage, which writes the
network to `network-config` on the boot partition of the image: the file
cloud-init reads on the first boot, in the format of netplan. The network
is joined by the `wlan0` interface, with an address from DHCP, and the
system does not wait for it to boot. Without these keys the step changes
nothing, and the wired network is used as Raspberry Pi OS does by default.

The password is written as it is in `network-config`, which anyone holding
the SD card can read. Networks without password and networks that
authenticate a user (EAP) cannot be set this way.

The script fails, before it touches the tree, when one of the two keys is
set without the other, when `WPA_COUNTRY` is missing, and on a name or a
password of another length or holding control characters.

## Image

```bash
scripts/build-image.sh                # build the image from build/pi-gen into out/
scripts/build-image.sh --dry-run      # print the command without running it
scripts/build-image.sh --tree DIR --out-dir DIR --docker COMMAND
scripts/build-image.sh --continue     # go on after a failed build
scripts/build-image.sh --help
scripts/build-image.sh --version
make image                            # fetch, assemble, then build; options in IMAGE_ARGS
```

`build-image.sh` runs the `build-docker.sh` of pi-gen in the tree, with the
`config` file of the tree, then moves what it left in the `deploy`
directory of the tree to `out/`: the image, named after the day of the
build as `image_YYYY-MM-DD-mypi.img.xz`, and the build logs. The script prints
the path of the newest image of `out/`.

`build-docker.sh` builds a container image from the tree, on Debian, and
runs the whole build of pi-gen in a privileged container named
`pigen_work`: the build mounts file systems and loop devices, and runs the
arm64 programs of the image through QEMU. It calls `sudo` by itself when
the container engine cannot be used by the current user or runs rootless.
The build downloads the packages of the system, so it needs the network,
some gigabytes of disk, and a long time on a machine that is not arm64.

The container is removed when the build succeeds, and left when it fails,
in which case the next build stops on it. Either remove it (`docker rm -v
pigen_work`) to start again, or pass `--continue` to go on in it from the
tree as it is now. `--keep-container` keeps it after a build that succeeds.

`--tree DIR` (or the `TREE_DIR` environment variable) and `--out-dir DIR`
(`OUT_DIR`) name other directories; `--docker COMMAND` (`DOCKER`) names the
container engine, `docker` by default. `make image` runs `make fetch` and
`make tree` first, so it always builds from a newly assembled tree: after
a failed build, call the script itself with `--continue`.

The script fails when the tree was not assembled by `build-tree.sh`, when
the container engine is not found, when `build-docker.sh` fails and when it
leaves nothing in `deploy`.

The image is written to an SD card as any Raspberry Pi OS image is, for
example with Raspberry Pi Imager, choosing it as a custom image.

## Password to change

One more key of the [settings file](#settings) is for an image made for
others, whose password is known to everyone who can read the settings:

| Key | Value |
| --- | --- |
| `EXPIRE_FIRST_USER_PASS` | `1` marks the password of the user as expired. Needs `FIRST_USER_PASS` |

The step [`stage/01-user`](stage/01-user/00-run.sh) of the stage then
expires the password in the image: the first login, on the console or over
SSH, asks for the password, has it changed and closes the session, and the
next logins use the new one. Until that first login the system accepts the
password of the settings.

## Access point

An image made for others knows no Wi-Fi network to join. Two keys of the
[settings file](#settings) make the system serve its own on its first
boot, so that it is reached without screen, keyboard nor cable:

| Key | Value |
| --- | --- |
| `AP_PASSWORD` | the password of the access point, of 8 to 63 characters. Needs `WPA_COUNTRY`; cannot be set with `WIFI_SSID` |
| `AP_SSID` | the start of the name of the access point: 1 to 27 letters, digits, `-` or `_`; `mypi` by default. Needs `AP_PASSWORD` |

With `AP_PASSWORD`, the step
[`stage/02-access-point`](stage/02-access-point/00-run.sh) of the stage
installs in the image:

| File of the image | Content |
| --- | --- |
| `/usr/local/sbin/mypi-net` | the command that starts the access point |
| `/etc/systemd/system/mypi-net.service` | the service, enabled, that runs `mypi-net boot` at every boot |
| `/etc/mypi/ap.conf` | the two settings, readable by root only |
| the `dnsmasq-base` package | what NetworkManager hands out addresses with |

At boot, `mypi-net boot` waits up to 30 seconds for the `wlan0` interface,
creates the NetworkManager profile `mypi-ap` when it does not exist, and
brings it up. The access point is named after `AP_SSID` and the last four
digits of the address of the interface, for example `mypi-ABCD`, so that
two systems made from the same image do not share a name. It is protected
by WPA2 with `AP_PASSWORD`. The system has the address `10.42.0.1` on its
network and gives an address to what joins it; nothing is routed further
unless the system has another connection.

```bash
ssh USER@10.42.0.1        # from a machine that joined the access point
mypi-net status           # on the system: the mode, the interface, the addresses
mypi-net help
```

Once created, the profile belongs to NetworkManager: `ap.conf` is read
again only if the profile is deleted. A system without `wlan0` boots all
the same, and the service fails when the access point cannot start.

The file `/etc/mypi/mode` holds `ap` or `client`; missing, it means `ap`.
In the `client` mode, with a profile named `mypi-wifi`, `mypi-net boot`
leaves NetworkManager 60 seconds to join that network, and starts the
access point only if it has not: the system stays reachable when the
network is gone. The mode is written by [`mypi-setup`](#setup).

The name and the password of the access point of a published image are
known to everyone: see [Password to change](#password-to-change) for the
user, and [Setup](#setup) for the password of the access point.

## Setup

With the [access point](#access-point), the step
[`stage/03-setup`](stage/03-setup/00-run.sh) of the stage also installs
`/usr/local/sbin/mypi-setup`, the command a user runs on the system, over
SSH, to make it theirs, and `/etc/profile.d/mypi-setup.sh`, which tells
about it at login as long as the system serves its access point.

```bash
sudo mypi-setup               # a menu of the commands below
sudo mypi-setup password      # change the password of the user who ran sudo
sudo mypi-setup wifi          # join a Wi-Fi network instead of serving the access point
sudo mypi-setup ap-password   # change the password of the access point
sudo mypi-setup ap            # go back to serving the access point
sudo mypi-setup country       # change the country whose Wi-Fi rules apply
sudo mypi-setup status        # the mode, the Wi-Fi interface, the addresses
mypi-setup help
```

The commands ask for what they need; passwords are asked twice and not
shown. A Wi-Fi password has 8 to 63 characters.

The Raspberry Pi has one Wi-Fi interface, which is either the access point
or the client of a network: `wifi`, `ap-password` and `ap` cut the sessions
that go through it. They are run in the background by `mypi-net`, in the
systemd unit `mypi-switch`, and `journalctl -u mypi-switch` shows what
happened. While one runs, another is refused.

| Command | What `mypi-net` does |
| --- | --- |
| `wifi` | `mypi-net join SSID FILE`: joins the network. Joined within 45 seconds, it becomes the profile `mypi-wifi` and the mode becomes `client`: the access point is gone, and the system is reached on that network, as `HOSTNAME.local` or by the address the network gave it. Otherwise nothing is kept of the network and the system goes back to what it was on: the network joined before, or the access point |
| `ap-password` | `mypi-net ap FILE`: changes the password of the profile `mypi-ap`, sets the mode to `ap` and starts the access point again |
| `ap` | `mypi-net ap`: sets the mode to `ap` and starts the access point again; the Wi-Fi network is kept but no longer joined by itself |

`FILE` holds the password, readable by root only, and is removed once
read. In the `client` mode, a boot where the network is not joined after
60 seconds starts the access point, with the password it last had, and
the next boot tries the network again.

Only networks protected by a password (WPA) can be joined, and the network
must be in range when the command runs.

## Development

```bash
make               # check the syntax of every script
make test          # run tests/test-*.sh
make format-check  # check the formatting of the scripts and of the text files
make lint          # analyse the scripts with shellcheck
make help          # list the targets and the options
```

The tests need neither root, network nor a container engine: they check
out a git repository they create. `make lint` needs `shellcheck`.
