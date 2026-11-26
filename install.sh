#!/bin/zsh
# Symlink cmux-kit into place. Safe to re-run: existing real files are backed up first.
emulate -L zsh
setopt err_exit no_unset

kit=${0:A:h}
stamp=$(date +%Y%m%d%H%M%S)

link() {  # repo-relative source, destination
  local src="$kit/$1" dest=$2
  mkdir -p "${dest:h}"
  if [[ -L $dest && $dest -ef $src ]]; then
    print "  ok      ${dest/#$HOME/~}"
    return
  fi
  if [[ -e $dest || -L $dest ]]; then
    mv "$dest" "$dest.bak-$stamp"
    print "  backup  ${dest/#$HOME/~} → ${dest:t}.bak-$stamp"
  fi
  ln -s "$src" "$dest"
  print "  linked  ${dest/#$HOME/~} → $1"
}

print "cmux-kit: installing from $kit"
link bin/wt                  ~/.local/bin/wt
link cmux/cmux.json          ~/.config/cmux/cmux.json
link cmux/automations.json   ~/.cmuxterm/automations.json

if [[ -z $(git config --global wt.branchPrefix 2>/dev/null) ]]; then
  print "  note    set your branch prefix: git config --global wt.branchPrefix <you>"
fi
[[ :$PATH: == *:$HOME/.local/bin:* ]] || print "  note    add ~/.local/bin to PATH"

if command -v cmux >/dev/null && cmux ping >/dev/null 2>&1; then
  CMUX_QUIET=1 cmux reload-config >/dev/null && print "  reload  cmux config"
  CMUX_QUIET=1 cmux automation reload >/dev/null && print "  reload  cmux automations"
fi

print
~/.local/bin/wt doctor
