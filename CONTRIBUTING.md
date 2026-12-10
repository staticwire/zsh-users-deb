# Contributing to zsh-users-deb

zsh-users-deb holds the recipes of six Debian packages in `packages/`, the scripts that build, check and publish them in `scripts/`, and the workflows that run those scripts. Bugs in a plugin or a completion itself belong to its upstream project in the [zsh-users](https://github.com/zsh-users) organization. Packaging bugs, such as a wrong path, a missing file or a failed upgrade, belong here.

## Before opening a PR

For anything beyond a typo or a one-line fix, open an issue first to agree on the direction.

## Development setup

Builds and tests run in Debian containers, so the host needs Docker and git. The linters run on the host: shellcheck, shfmt, actionlint and zizmor.

```sh
git clone https://github.com/staticwire/zsh-users-deb.git
cd zsh-users-deb
docker build --tag zsh-users-deb-build image
```

## Running the checks locally

CI runs the same commands. The linters:

```sh
shellcheck -x scripts/*.sh packages/*/install.sh tests/*.bats
shfmt -d -i 2 -ci scripts/*.sh packages/*/install.sh tests/*.bats
actionlint
zizmor --offline --pedantic .
```

The bats tests, in the trixie image, which has `dpkg` for the tests of version order:

```sh
docker run --rm --env DEBIAN_FRONTEND=noninteractive --volume "$PWD:/repo:ro" --workdir /repo "$(scripts/image.sh image/Dockerfile)" bash -c 'apt-get update -qq && apt-get install -qq -y --no-install-recommends apt-utils bats git gpg gpg-agent gpgv jq >/dev/null && bats tests'
```

The build of a package clones its upstream with `scripts/fetch.sh` and runs `scripts/build.sh`, which builds in the image without network access:

```sh
scripts/fetch.sh zsh-autosuggestions HEAD build/src/zsh-autosuggestions
scripts/build.sh zsh-autosuggestions build/src/zsh-autosuggestions build/debs
```

`zsh-syntax-highlighting`, `zsh-history-substring-search` and `zsh-antigen` build the same way. `zsh-completions` also takes the files that Debian packages install, which `scripts/conflicts.sh` lists from the Contents of the supported releases, and the keyring package builds from this repository:

```sh
mkdir -p build/conflicts
docker run --rm --volume "$PWD:/repo:ro" --volume "$PWD/build/conflicts:/out" "$(scripts/image.sh image/sid.Dockerfile)" /repo/scripts/conflicts.sh /out
scripts/fetch.sh zsh-completions HEAD build/src/zsh-completions
scripts/build.sh zsh-completions build/src/zsh-completions build/debs build/conflicts
scripts/build.sh zsh-users-deb-archive-keyring . build/debs
```

With the six packages in `build/debs`, lintian and the install test run in their images:

```sh
docker run --rm --volume "$PWD:/repo:ro" --volume "$PWD/build/debs:/debs:ro" "$(scripts/image.sh image/sid.Dockerfile)" /repo/scripts/lint.sh /debs
docker run --rm --volume "$PWD:/repo:ro" --volume "$PWD/build/debs:/debs:ro" "$(scripts/image.sh image/Dockerfile)" /repo/scripts/test-install.sh /debs
```

`test-install.sh` installs the Debian packages of the same names and a stand-in for the package of the openSUSE Build Service, upgrades them to the packages in `/debs`, loads every plugin in zsh and purges the packages. CI runs it in every Debian image of `image/`.

## Conventions

- Bash with `set -euo pipefail` in every script that runs on its own. Scripts pass `shellcheck` and are formatted with `shfmt -i 2 -ci`.
- Changes to the behavior of a script come with a test: a bats test in `tests/` for what runs without the network, or a check in `scripts/test-install.sh` or `tests/load.zsh` for what only an installed package shows.
- Each recipe in `packages/<package>/` holds `control`, `install.sh` and an `upstream` or a `native` file, and `tests/recipes.bats` checks them. Recipes with an `upstream` file also hold `README.Debian`.
- Changes to `packages/<package>/`, `scripts/build-deb.sh`, `scripts/deb.sh`, `scripts/lib.sh` or `scripts/version.sh` publish a new Debian revision of the upstream packages they affect on the next publish run. The keyring package has no revision: a commit to `keys/`, `LICENSE` or its recipe gives it a new version.
- Each line of the file `withdrawn` names a package and a version, as `zsh-completions 0.36.0+git186.80894da-2`. `resolve.sh` does not build that version, and the next publish run that signs the index drops it from the archive, so the package keeps its other published versions until its upstream has a new commit. Publish with `resign-only` drops it without building anything.
- GitHub Actions are pinned by commit SHA with the version in a comment, and container images by digest: `scripts/image.sh` refuses an image without one.
- Commit messages follow Conventional Commits with the package or the area as scope, as `feat(keyring): add archive key and keyring package` or `feat(ci): check upstreams every hour`.

## PR workflow

PRs are squash-merged, so the PR title becomes the commit subject on `main` and follows the same convention. One PR holds one logical change. The required check `ci-ok` passes only when every job of `ci.yml` passes.

## Reporting bugs

Open an issue on GitHub. Security issues are never public issues: follow `SECURITY.md`.
