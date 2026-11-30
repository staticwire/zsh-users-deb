# Usage: zsh -f tests/load.zsh, as a user, once test-install.sh has installed the packages
# Fails when a plugin errs or prints on load, or a completion does not autoload.

typeset -i failed=0

# expect <name> <expected output> <code>
expect() {
  local out
  if ! out=$(zsh -fic $3 2>&1); then
    print -r -- "FAIL $1, exit status $?:"
    print -r -- $out
    failed=1
  elif [[ $out != $~2 ]]; then
    print -r -- "FAIL $1, output:"
    print -r -- $out
    failed=1
  else
    print -r -- "ok   $1"
  fi
}

share=/usr/share
antigen_tag=${$(dpkg-query -W -f '${Version}' zsh-antigen)%%+git*}

expect zsh-autosuggestions '' "
  source $share/zsh-autosuggestions/zsh-autosuggestions.zsh
  (( \$+functions[_zsh_autosuggest_start] ))"

expect zsh-syntax-highlighting '' "
  source $share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  (( \$+functions[_zsh_highlight] ))"

expect zsh-history-substring-search '' "
  source $share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  source $share/zsh-history-substring-search/zsh-history-substring-search.zsh
  (( \$+functions[history-substring-search-up] ))"

expect zsh-antigen "*v$antigen_tag*" "
  source $share/zsh-antigen/antigen.zsh
  antigen version"

expect zsh-completions '' '
  autoload -Uz compinit && compinit -u -d $HOME/.zcompdump
  missing=()
  for f in ${(f)"$(dpkg-query -L zsh-completions)"}; do
    [[ $f == /usr/share/zsh/vendor-completions/_* ]] || continue
    [[ $(head -n 1 $f) == "#compdef"* ]] || continue
    (( $+functions[${f:t}] )) || missing+=(${f:t})
  done
  (( ! $#missing )) || { print -r -- "not autoloaded: $missing"; return 1 }'

exit $failed
