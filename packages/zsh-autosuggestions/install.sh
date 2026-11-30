# shellcheck shell=bash
check_license LICENSE 4598a6be0b8d7f2b708da5259d2a30d4e15e59b3c66781bab9e27744a9f859d8

install -Dm644 zsh-autosuggestions.zsh "$DEST/usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
install_doc README.md
install_doc CHANGELOG.md changelog
copyright_dep5 Expat "$(copyright_lines LICENSE)" LICENSE
