# shellcheck shell=bash
# Upstream has no license file: the license is the header comment of the script.
header_comment zsh-history-substring-search.zsh >"$SRC/.license"
check_license "$SRC/.license" eb121461e60444bbdbeed13726fd0a1d76e2bffdda7f46e89f03663051144179

install -Dm644 zsh-history-substring-search.zsh \
  "$DEST/usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh"
install_doc README.md
copyright_dep5 BSD-3-clause "$(copyright_lines "$SRC/.license")" "$SRC/.license"
