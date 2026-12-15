#!/usr/bin/env bash

# STARSHIP_CONFIG comes from 00-env (global.env); fall back to the
# repo derivation if it is unset (00-env failed or fragment order
# changed). NOTE: unlike fish, bash skips starship inside distrobox
# (fastfetch greeting only) - preserved legacy behavior.
export STARSHIP_CONFIG="${STARSHIP_CONFIG:-$DOTFILES/starship/src/starship.toml}"

function setup() {
  if command -v starship &>/dev/null; then
    if [ -z "${DISTROBOX_ENTER_PATH+x}" ]; then
      eval "$(starship init bash)"
    fi
  fi

  if [ -n "${DISTROBOX_ENTER_PATH:-}" ]; then
    if command -v fastfetch &>/dev/null; then
      fastfetch
    fi
  fi
}

setup

unset setup
