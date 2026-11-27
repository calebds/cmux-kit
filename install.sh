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

seed() {  # repo-relative snapshot, destination: copied only if the destination is missing
  local src="$kit/$1" dest=$2
  if [[ ! -e $dest ]]; then
    mkdir -p "${dest:h}"
    cp "$src" "$dest"
    print "  copied  ${dest/#$HOME/~} ← $1"
  elif cmp -s "$src" "$dest"; then
    print "  ok      ${dest/#$HOME/~}"
  else
    print "  note    ${dest/#$HOME/~} differs from $1 (left as is; diff them to merge)"
  fi
}

print "cmux-kit: installing from $kit"
if command -v brew >/dev/null; then
  if brew bundle check --no-upgrade --file "$kit/Brewfile" >/dev/null 2>&1; then
    print "  ok      Brewfile dependencies"
  else
    print "  brew    installing Brewfile dependencies"
    brew bundle install --no-upgrade --file "$kit/Brewfile"
  fi
else
  print "  note    install Homebrew (https://brew.sh), then re-run to get the Brewfile dependencies"
fi
link bin/wt                  ~/.local/bin/wt
link cmux/cmux.json          ~/.config/cmux/cmux.json
link cmux/automations.json   ~/.cmuxterm/automations.json
link yazi/yazi.toml          ~/.config/yazi/yazi.toml
link lazygit/config.yml      ~/Library/Application\ Support/lazygit/config.yml
seed claude/settings.json    ~/.claude/settings.json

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
