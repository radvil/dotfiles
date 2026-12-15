#!/usr/bin/env bash
# shellcheck disable=SC1091
#
# Upstream nvm (bash fallback) sharing the SAME version tree as
# fish's nvm.fish: ~/.local/share/nvm/versions/node/<version>.
# NVM_DIR must be exported BEFORE sourcing nvm.sh. The upstream
# script itself lives in the legacy checkout at ~/.config/nvm;
# storage is redirected to the unified location via NVM_DIR.
# Fish-primary: nvm.fish auto-activation/.nvmrc switching is a
# fish feature; in bash run `nvm use` manually.

function setup() {
  local nvm_root="${XDG_DATA_HOME:-$HOME/.local/share}/nvm"
  local nvm_script=""
  export NVM_DIR="$nvm_root"

  if [ -s "$HOME/.config/nvm/nvm.sh" ]; then
    nvm_script="$HOME/.config/nvm/nvm.sh"
  elif [ -s "$nvm_root/nvm.sh" ]; then
    nvm_script="$nvm_root/nvm.sh"
  fi

  if [ -n "$nvm_script" ]; then
    # shellcheck disable=SC1090
    . "$nvm_script"
    [ -s "$HOME/.config/nvm/bash_completion" ] && . "$HOME/.config/nvm/bash_completion"
  fi
}

setup
unset setup
