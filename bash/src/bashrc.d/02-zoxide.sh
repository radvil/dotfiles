#!/usr/bin/env bash

function setup() {
  if command -v zoxide &>/dev/null; then
    eval "$(zoxide init bash)"
    # ALT+M to call zmux (interactive only - bind errors otherwise)
    case "$-" in
    *i*) bind '"\em": "zmux\n"' ;;
    esac
  fi
}

setup

unset setup
