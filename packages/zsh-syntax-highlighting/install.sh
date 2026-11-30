# shellcheck shell=bash
check_license COPYING.md d810908db3cb75d30e46f5e55b18c8f483e1bc625b8f7dc5a581f5ad353af82e

# Inside a git work tree the Makefile writes the upstream commit to .revision-hash.
make install PREFIX=/usr DESTDIR="$DEST"
rm "$(doc_dir)/COPYING.md"
mv "$(doc_dir)/changelog.md" "$(doc_dir)/changelog"
copyright_dep5 BSD-3-clause "$(copyright_lines COPYING.md)" COPYING.md
