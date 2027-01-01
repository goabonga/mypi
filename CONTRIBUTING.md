# Contributing to mypi

Thanks for taking the time to contribute. This document is the short version
of how to propose a change and what the project expects in return.

## Code of Conduct

Participation in this project is governed by the
[Code of Conduct](CODE_OF_CONDUCT.md). By contributing you agree to abide by
its terms.

## Development setup

You need a Linux system with `bash`, `make`, `git` and `shellcheck`. The
tests need neither root, network nor a container engine; what builds an
image is listed in the [README](README.md).

```bash
git clone https://github.com/goabonga/mypi.git
cd mypi
make
```

## Quality gates

Before pushing, make sure your code passes the same gates the `ci` workflow
runs:

```bash
make format-check
make lint
make test
uv tool run multicz validate --strict
```

## Documentation

A change users can see is described in `README.md`, in a `docs` commit
after the code and its tests.

## Commit messages

Commit messages MUST follow
[Conventional Commits](https://www.conventionalcommits.org/). They drive the
version bump and CHANGELOG computed by
[multicz](https://github.com/goabonga/multicz).

| Type | Effect on version | Use it for |
| --- | --- | --- |
| `feat` | minor | new capability |
| `fix` | patch | bug fix |
| `perf` | patch | performance improvement |
| `refactor`, `docs`, `test`, `chore`, `ci`, `build`, `style` | none | maintenance |
| `feat!` / `BREAKING CHANGE:` | major | incompatible change |

Only commits that touch the tracked paths (the scripts checking out
pi-gen, assembling the tree and building the image, `stage/**`,
`pi-gen.pin`, `release.conf` and `Makefile`) trigger a release. Do not append `Co-Authored-By` trailers.
Commits must be signed: add the `resign` label to a pull request to have
its commits re-signed.

## Releasing

Releases are automated. A push to `main` starts a strictly ordered
pipeline: `resign-main` (re-signs unsigned commits), then `ci`, then
`release`, each starting when the previous one completed. The `release`
workflow runs `multicz bump` (signed commit and tag), creates the GitHub
release, then builds the image of the tag with `release.conf` and
attaches it to the release. In pull requests, the `image` job of `ci`
builds the same image and keeps it as an artifact for a week. Maintainers do not bump
versions or edit the changelog by hand.

## Reporting bugs and asking for features

Please open a GitHub issue. For security-sensitive reports, follow
[SECURITY.md](SECURITY.md) instead of the public tracker.
