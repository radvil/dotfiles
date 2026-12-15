#!/usr/bin/env bash

function install_tpm() {
  local plugins_dir="$HOME/.tmux/plugins"
  mkdir -p "$plugins_dir"
  # Clone TPM only once - never wipe existing plugins on reinstall.
  if [ ! -d "$plugins_dir/tpm" ]; then
    git clone https://github.com/tmux-plugins/tpm "$plugins_dir/tpm"
  fi
  # Source + plugin install require a running tmux server.
  if pgrep -x tmux >/dev/null 2>&1; then
    tmux source ~/.tmux.conf
    tmux run-shell ~/.tmux/plugins/tpm/bindings/install_plugins
  fi
}

install_tpm

unset install_tpm
