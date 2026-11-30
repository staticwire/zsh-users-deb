# shellcheck shell=bash
# assemble_deb <root> <control> <version> <deb>
# Compresses docs, normalizes modes and times, writes DEBIAN/ and builds <deb>.
assemble_deb() {
  local dest=$1 control=$2 version=$3 deb=$4 size extra

  # Upstream install steps write into <root>, and dpkg runs maintainer scripts as root.
  if [[ -L $dest || -L $dest/DEBIAN || ! -d $dest/DEBIAN ]]; then
    echo "deb.sh: $dest/DEBIAN is not the directory build-deb.sh made" >&2
    return 1
  fi
  extra=$(find "$dest/DEBIAN" -mindepth 1)
  if [[ -n $extra ]]; then
    echo "deb.sh: DEBIAN/ holds files that no recipe writes: $extra" >&2
    return 1
  fi

  # Debian Policy 12.3 and 12.7: changelogs always, other docs over 4 KiB.
  find "$dest/usr/share/doc" -type f ! -name copyright ! -name README.Debian ! -name '*.gz' -print0 |
    while IFS= read -r -d '' f; do
      case ${f##*/} in
        changelog* | NEWS*) gzip -9n "$f" ;;
        *) if (($(stat -c %s "$f") > 4096)); then gzip -9n "$f"; fi ;;
      esac
    done

  find "$dest" -type d -exec chmod 0755 {} +
  find "$dest" -type f -exec chmod 0644 {} +

  (cd "$dest" && find . -path ./DEBIAN -prune -o -type f -printf '%P\0' |
    LC_ALL=C sort -z | xargs -0 -r md5sum) >"$dest/DEBIAN/md5sums"

  # The rule of dpkg-gencontrol: files and symlinks in KiB rounded up, 1 for
  # anything else.
  size=$(cd "$dest" && find . -path ./DEBIAN -prune -o ! -path . -printf '%y %s\n' |
    awk '{ if ($1 == "f" || $1 == "l") s += int(($2 + 1023) / 1024); else s += 1 } END { print s }')

  awk -v v="$version" -v s="$size" '
    { print }
    /^Package:/ { print "Version: " v }
    /^Maintainer:/ { print "Installed-Size: " s }
  ' "$control" >"$dest/DEBIAN/control"
  chmod 0644 "$dest/DEBIAN/control" "$dest/DEBIAN/md5sums"

  find "$dest" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +

  dpkg-deb --root-owner-group -Zxz --build "$dest" "$deb" >/dev/null
  echo "$deb"
}
