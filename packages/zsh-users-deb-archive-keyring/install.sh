# shellcheck shell=bash
install -d "$DEST/usr/share/keyrings"
gpg --batch --no-options --homedir "$(mktemp -d)" --dearmor \
  --output "$DEST/usr/share/keyrings/zsh-users-deb-archive-keyring.pgp" keys/zsh-users-deb-archive-keyring.asc
copyright_dep5 Expat "$(copyright_lines LICENSE)" LICENSE
