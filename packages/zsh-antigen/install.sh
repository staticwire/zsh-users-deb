# shellcheck shell=bash
check_license LICENSE 0a099072ea285577ea92fcc64a730b428b1c106535508d009349480eb063ec55

zsh ./configure
make build VERSION="$(<VERSION)" PWD="$PWD"
if ! git diff --quiet -- bin/antigen.zsh; then
  echo "$PKG: bin/antigen.zsh differs from the committed copy:" >&2
  git diff --stat -- bin/antigen.zsh >&2
fi

install -Dm644 bin/antigen.zsh "$DEST/usr/share/zsh-antigen/antigen.zsh"
install_doc README.mkd
install_doc CHANGELOG.md changelog
copyright_dep5 Expat "2012-2015 Shrikant Sharat Kandula, http://sharats.me." LICENSE
