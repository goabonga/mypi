# mypi

Build a Raspberry Pi OS Lite image for the Raspberry Pi 3 Model B+ with pi-gen.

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
