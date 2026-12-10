# shellcheck shell=bash
# Helpers for the published archive: InRelease checked with the key in
# keys/, every other file by its SHA256 in InRelease or Packages.

archive_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
archive_key=${ARCHIVE_KEY:-$archive_root/keys/zsh-users-deb-archive-keyring.asc}
withdrawn_list=$archive_root/withdrawn

# fetch_index <url> <dir> [--allow-empty]
# Writes <dir>/Packages, empty with --allow-empty when <url> has no archive.
fetch_index() {
  local url=$1 dir=$2 allow_empty=${3:-} code sum home subkeys status signers
  code=$(curl --silent --show-error --proto '=https' --tlsv1.2 --retry 3 --retry-connrefused --max-time 60 \
    --output "$dir/InRelease" --write-out '%{http_code}' "$url/InRelease")
  if [[ $code == 404 && $allow_empty == --allow-empty ]]; then
    echo "No archive at $url, so it starts empty" >&2
    : >"$dir/Packages"
    return 0
  fi
  if [[ $code != 200 ]]; then
    echo "archive.sh: $url/InRelease answered $code" >&2
    return 1
  fi

  home=$(mktemp -d)
  gpg --batch --no-options --homedir "$home" --dearmor --output "$dir/keyring.gpg" "$archive_key"
  subkeys=$(gpg --batch --quiet --no-options --homedir "$home" --show-keys --with-colons --fixed-list-mode "$archive_key" |
    awk -F: '$1 == "sub" { s = ($2 !~ /[rei]/ && $12 ~ /s/); next } $1 == "fpr" && s { print $10; s = 0 }')
  status=$(gpgv --quiet --status-fd 1 --keyring "$dir/keyring.gpg" --output "$dir/Release" "$dir/InRelease") || status=''
  signers=$(awk '$1 == "[GNUPG:]" && $2 == "VALIDSIG" { print $3 }' <<<"$status")
  if [[ -z $signers || -z $subkeys ]] || grep -qE '^\[GNUPG:\] (EXPKEYSIG|REVKEYSIG|EXPSIG|BADSIG|ERRSIG) ' <<<"$status" ||
    grep -qvxF -f <(printf '%s\n' "$subkeys") <<<"$signers"; then
    echo "archive.sh: InRelease of $url is not a good signature of a usable subkey in $archive_key" >&2
    printf '%s\n' "$status" >&2
    return 1
  fi
  sum=$(awk '/^SHA256:/ { s = 1; next } /^[^ ]/ { s = 0 } s && $3 == "Packages" { print $1 }' "$dir/Release")
  if [[ ! $sum =~ ^[0-9a-f]{64}$ ]]; then
    echo "archive.sh: InRelease of $url lists no SHA256 of Packages" >&2
    return 1
  fi
  fetch_file "$url/Packages" "$sum" "$dir/Packages"
}

# fetch_file <url> <sha256> <file>
fetch_file() {
  curl --fail --silent --show-error --proto '=https' --tlsv1.2 --retry 3 --retry-connrefused --max-time 120 \
    --output "$3" "$1"
  if ! sha256sum --check --status <<<"$2  $3"; then
    echo "archive.sh: $1 does not match its SHA256 in the signed index" >&2
    return 1
  fi
}

# by_hash <file> <dir>
# Copies <file> into <dir>/by-hash/SHA256 and <dir>/by-hash/SHA512, named by its hashes.
by_hash() {
  local type
  for type in SHA256 SHA512; do
    mkdir -p "$2/by-hash/$type"
    cp "$1" "$2/by-hash/$type/$("${type,,}sum" <"$1" | cut -d' ' -f1)"
  done
}

# packages_tsv <Packages>
# Prints package, version, filename and SHA256 of each entry, separated by tabs.
packages_tsv() {
  awk 'BEGIN { RS = ""; FS = "\n" }
    {
      p = v = f = s = ""
      for (i = 1; i <= NF; i++) {
        if ($i ~ /^Package: /) p = substr($i, 10)
        else if ($i ~ /^Version: /) v = substr($i, 10)
        else if ($i ~ /^Filename: /) f = substr($i, 11)
        else if ($i ~ /^SHA256: /) s = substr($i, 9)
      }
      if (p !~ /^[a-z0-9][a-z0-9.+-]+$/ || v !~ /^[0-9][A-Za-z0-9.+~-]*$/ ||
          f !~ /^pool\/[A-Za-z0-9.+~_-]+\.deb$/ || s !~ /^[0-9a-f]{64}$/) {
        print "archive.sh: malformed entry " NR " in Packages" > "/dev/stderr"
        exit 1
      }
      print p "\t" v "\t" f "\t" s
    }' "$1"
}

# withdrawn <package> <version>
# Succeeds when the file withdrawn has the line <package> <version>.
withdrawn() {
  [[ -f $withdrawn_list ]] &&
    awk -v p="$1" -v v="$2" 'NF == 2 && $1 == p && $2 == v { f = 1 } END { exit !f }' "$withdrawn_list"
}

# drop_withdrawn <tsv>
# Prints the lines of <tsv>, from packages_tsv, whose package and version the file withdrawn does not list.
drop_withdrawn() {
  local pkg version rest
  while IFS=$'\t' read -r pkg version rest; do
    if withdrawn "$pkg" "$version"; then
      echo "withdrawn $pkg $version" >&2
    else
      printf '%s\t%s\t%s\n' "$pkg" "$version" "$rest"
    fi
  done <"$1"
}

# check_control <deb>
# Fails unless the control part of <deb> holds only control and md5sums, so no maintainer scripts.
check_control() {
  local members
  members=$(dpkg-deb --ctrl-tarfile "$1" | tar -t | LC_ALL=C sort | tr '\n' ' ')
  if [[ $members != "./ ./control ./md5sums " ]]; then
    echo "archive.sh: $1 has the control members $members" >&2
    return 1
  fi
}

# check_files <deb> <package>
# Fails unless <deb> holds only plain files and directories of root, writable by the owner alone, in /usr/share/<package>/, /usr/share/doc/<package>/, the lintian override of <package> or the paths below.
check_files() {
  local extra='' numeric names bad
  case $2 in
    zsh-completions) extra='^[.]/usr/share/zsh/(vendor-completions/(_[^/]+)?)?$' ;;
    zsh-users-deb-archive-keyring) extra='^[.]/usr/share/keyrings/(zsh-users-deb-archive-keyring[.]pgp)?$' ;;
  esac
  numeric=$(dpkg-deb --fsys-tarfile "$1" | tar -tv --numeric-owner) || return 1
  names=$(dpkg-deb --fsys-tarfile "$1" | tar -tv) || return 1
  bad=$(
    awk -v pkg="$2" -v extra="$extra" '
      function under(dir) { return substr($6, 1, length(dir)) == dir }
      !/^[-d]r[-w][-x]r-[-x]r-[-x] 0\/0 +[0-9]+ [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9] [^ ]+$/ ||
        $6 ~ /\/\.\.(\/|$)/ ||
        !($6 ~ /^\.\/(usr\/(share\/(doc\/|lintian\/(overrides\/)?)?)?)?$/ || $6 == "./usr/share/lintian/overrides/" pkg ||
          under("./usr/share/" pkg "/") || under("./usr/share/doc/" pkg "/") || (extra != "" && $6 ~ extra))' <<<"$numeric"
    awk '$2 != "root/root"' <<<"$names"
  ) || return 1
  if [[ -z $numeric || -n $bad ]]; then
    echo "archive.sh: $1 holds ${bad//$'\n'/ }" >&2
    return 1
  fi
}

# check_deb <deb>
# Fails unless <deb> passes check_control and check_files and is named after its Package and Version, of a recipe in packages/.
check_deb() {
  local pkg version
  check_control "$1" || return 1
  pkg=$(dpkg-deb --field "$1" Package) || return 1
  version=$(dpkg-deb --field "$1" Version) || return 1
  if [[ ! $pkg =~ ^[a-z0-9][a-z0-9.+-]+$ || ${1##*/} != "${pkg}_${version}_all.deb" || ! -d $archive_root/packages/$pkg ]]; then
    echo "archive.sh: $1 holds $pkg $version" >&2
    return 1
  fi
  check_files "$1" "$pkg"
}

check_recipe_control() {
  local pkg version size
  pkg=$(dpkg-deb --field "$1" Package) || return 1
  version=$(dpkg-deb --field "$1" Version) || return 1
  size=$(dpkg-deb --field "$1" Installed-Size) || return 1
  if [[ ! $version =~ ^[0-9][A-Za-z0-9.+~-]*$ || ! $size =~ ^[0-9]+$ ]] ||
    ! diff <(awk -v v="$version" -v s="$size" '
      { print }
      /^Package:/ { print "Version: " v }
      /^Maintainer:/ { print "Installed-Size: " s }
    ' "$archive_root/packages/$pkg/control") <(dpkg-deb --info "$1" control) >&2; then
    echo "archive.sh: the control of $1 differs from packages/$pkg/control" >&2
    return 1
  fi
}

# newest <version>...
# Prints the highest of the versions in the order of dpkg.
newest() {
  local max=$1 v
  for v in "${@:2}"; do
    if dpkg --compare-versions "$v" gt "$max"; then
      max=$v
    fi
  done
  printf '%s\n' "$max"
}

clone() {
  local attempt
  for attempt in 1 2 3; do
    if git clone --quiet "$@"; then
      return 0
    fi
    sleep $((attempt * 10))
  done
  echo "archive.sh: git clone $* failed three times" >&2
  return 1
}
