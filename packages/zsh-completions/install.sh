# shellcheck shell=bash
check_license LICENSE 06f527f610f2d623f6a9d0be48729952ce4654c7fb1b5618afcd879750e1c419

vendor=$EXTRA/vendor-completions.txt
own=$EXTRA/zsh-completions.txt
if [[ -z $EXTRA || ! -f $vendor || ! -f $own ]]; then
  echo "$PKG: needs the output of scripts/conflicts.sh as <extra>" >&2
  exit 1
fi

dir=$DEST/usr/share/zsh/vendor-completions
install -d "$dir"
left_out=()
shadowed=()
for f in src/_*; do
  name=${f#src/}
  owners=$(awk -F '\t' -v p="usr/share/zsh/vendor-completions/$name" '$1 == p { print $2 }' "$vendor")
  if [[ -n $owners ]]; then
    left_out+=("$name ($owners)")
    continue
  fi
  if grep -qxF -- "$name" "$own"; then
    shadowed+=("$name")
  fi
  install -m644 "$f" "$dir/$name"
done

install_doc README.md
{
  cat "$RECIPE/README.Debian"
  echo
  echo 'Left out, because another Debian package installs the same file:'
  echo
  printf '    %s\n' "${left_out[@]:-none}"
  echo
  echo 'Also shipped by zsh itself. vendor-completions comes first in fpath,'
  echo 'so these files take precedence over the ones of zsh:'
  echo
  printf '    %s\n' "${shadowed[@]:-none}"
} >"$(doc_dir)/README.Debian"

copyright_dep5 Zsh "$(sed -n '1,/All rights reserved/p' LICENSE)" LICENSE \
  "Each file in /usr/share/zsh/vendor-completions/ can state its own copyright and license in its header, which takes precedence over the license below."
