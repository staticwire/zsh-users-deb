# zsh-users-deb

<!-- Glyph of the OpenSSF badge: assets/openssf-glyph.svg, shield-check-16 of Octicons (https://github.com/primer/octicons), MIT License in assets/octicons-LICENSE -->
<p>
  <a href="https://github.com/staticwire/zsh-users-deb/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/staticwire/zsh-users-deb/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/staticwire/zsh-users-deb/actions/workflows/publish.yml"><img alt="Publish" src="https://github.com/staticwire/zsh-users-deb/actions/workflows/publish.yml/badge.svg"></a>
  <a href="#verify"><img alt="SLSA level 3" src="https://slsa.dev/images/gh-badge-level3.svg"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-teal?logo=opensourceinitiative&amp;logoColor=white"></a>
  <br>
  <a href="https://www.bestpractices.dev/projects/17330"><img alt="OpenSSF Best Practices" src="https://img.shields.io/cii/level/17330?label=OpenSSF&amp;logo=data:image/svg%2bxml;base64,PHN2ZyBmaWxsPSIjZmZmZmZmIiB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIxNiIgaGVpZ2h0PSIxNiIgdmlld0JveD0iMCAwIDE2IDE2Ij48cGF0aCBkPSJtOC41MzMuMTMzIDUuMjUgMS42OEExLjc1IDEuNzUgMCAwIDEgMTUgMy40OFY3YzAgMS41NjYtLjMyIDMuMTgyLTEuMzAzIDQuNjgyLS45ODMgMS40OTgtMi41ODUgMi44MTMtNS4wMzIgMy44NTVhMS42OTcgMS42OTcgMCAwIDEtMS4zMyAwYy0yLjQ0Ny0xLjA0Mi00LjA0OS0yLjM1Ny01LjAzMi0zLjg1NUMxLjMyIDEwLjE4MiAxIDguNTY2IDEgN1YzLjQ4YTEuNzUgMS43NSAwIDAgMSAxLjIxNy0xLjY2N2w1LjI1LTEuNjhhMS43NDggMS43NDggMCAwIDEgMS4wNjYgMFptLS42MSAxLjQyOS4wMDEuMDAxLTUuMjUgMS42OGEuMjUxLjI1MSAwIDAgMC0uMTc0LjIzN1Y3YzAgMS4zNi4yNzUgMi42NjYgMS4wNTcgMy44NTkuNzg0IDEuMTk0IDIuMTIxIDIuMzQyIDQuMzY2IDMuMjk4YS4xOTYuMTk2IDAgMCAwIC4xNTQgMGMyLjI0NS0uOTU3IDMuNTgyLTIuMTAzIDQuMzY2LTMuMjk3QzEzLjIyNSA5LjY2NiAxMy41IDguMzU4IDEzLjUgN1YzLjQ4YS4yNS4yNSAwIDAgMC0uMTc0LS4yMzhsLTUuMjUtMS42OGEuMjUuMjUgMCAwIDAtLjE1MyAwWk0xMS4yOCA2LjI4bC0zLjUgMy41YS43NS43NSAwIDAgMS0xLjA2IDBsLTEuNS0xLjVhLjc0OS43NDkgMCAwIDEgLjMyNi0xLjI3NS43NDkuNzQ5IDAgMCAxIC43MzQuMjE1bC45Ny45NyAyLjk3LTIuOTdhLjc1MS43NTEgMCAwIDEgMS4wNDIuMDE4Ljc1MS43NTEgMCAwIDEgLjAxOCAxLjA0MloiLz48L3N2Zz4="></a>
  <a href="#install"><img alt="Debian bookworm, trixie, forky and sid" src="https://img.shields.io/badge/Debian-bookworm%20%7C%20trixie%20%7C%20forky%20%7C%20sid-ce0058?logo=debian&amp;logoColor=white"></a>
</p>

Unofficial Debian packages of five [zsh-users](https://github.com/zsh-users) projects, from the default branch of each upstream repository:

| Package | Upstream |
|---|---|
| `zsh-completions` | [zsh-users/zsh-completions](https://github.com/zsh-users/zsh-completions) |
| `zsh-autosuggestions` | [zsh-users/zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions) |
| `zsh-syntax-highlighting` | [zsh-users/zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting) |
| `zsh-history-substring-search` | [zsh-users/zsh-history-substring-search](https://github.com/zsh-users/zsh-history-substring-search) |
| `zsh-antigen` | [zsh-users/antigen](https://github.com/zsh-users/antigen) |

`zsh-users-deb-archive-keyring` carries the key that signs the apt repository.

The openSUSE Build Service repositories under `shells:zsh-users` also served Debian, and they have been empty since November 2026 ([zsh-users/zsh-syntax-highlighting#998](https://github.com/zsh-users/zsh-syntax-highlighting/issues/998)).

## Install

The apt repository at `https://staticwire.github.io/zsh-users-deb/` serves Debian 12 bookworm, Debian 13 trixie, testing (forky) and sid. CI installs the packages on all four.

Download the key to the path that the keyring package owns:

```bash
sudo curl -fsSL -o /usr/share/keyrings/zsh-users-deb-archive-keyring.pgp https://staticwire.github.io/zsh-users-deb/zsh-users-deb-archive-keyring.pgp
```

`gpg --show-keys /usr/share/keyrings/zsh-users-deb-archive-keyring.pgp` prints the fingerprint of its primary key, `7E8DE4E00FBAA1849E4C38C6596EEBFC6960D199`.

Add the repository:

```bash
sudo tee /etc/apt/sources.list.d/zsh-users-deb.sources <<'EOF'
Types: deb
URIs: https://staticwire.github.io/zsh-users-deb/
Suites: /
Signed-By: /usr/share/keyrings/zsh-users-deb-archive-keyring.pgp
EOF
```

The repository is flat: `Suites: /` names its root, and the entry has no `Components` line.

Install the keyring package and the packages you need:

```bash
sudo apt update
sudo apt install zsh-users-deb-archive-keyring zsh-completions zsh-autosuggestions zsh-syntax-highlighting zsh-history-substring-search zsh-antigen
```

The keyring package takes over the downloaded file, and its updates bring new and revoked keys.

Versions read `<last tag>+git<commits since the tag>.<commit>-<revision>`, as in `0.8.0+git8.e6683f2-1`. They sort above the versions of the Debian packages `zsh-autosuggestions`, `zsh-syntax-highlighting` and `zsh-antigen`, so apt upgrades those to the packages here. `zsh-completions` from the openSUSE Build Service upgrades the same way.

## Load

Add the plugins to `~/.zshrc`, with zsh-history-substring-search after zsh-syntax-highlighting:

```zsh
source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
source /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down
```

Antigen loads from `/usr/share/zsh-antigen/antigen.zsh`. Completions of `zsh-completions` load in every shell that runs `compinit`, except files that another Debian package installs: `/usr/share/doc/zsh-completions/README.Debian` lists them.

## Verify

GitHub Actions attests the build provenance of every published package from the reusable workflow `build.yml`. `gh` checks a downloaded package against it:

```bash
apt download zsh-completions
gh attestation verify zsh-completions_*.deb --repo staticwire/zsh-users-deb --signer-workflow staticwire/zsh-users-deb/.github/workflows/build.yml --source-ref refs/heads/main
```

With `--predicate-type https://spdx.dev/Document/v2.3`, the same command checks the SPDX SBOM of the build, which names the upstream commit of each package.
