#!/usr/bin/env bash
# SSH component setup (distro-agnostic).
#
# Private keys are intentionally NOT stored in this repo and NOT
# decrypted by any script here. They live in ~/.ssh/ (mode 600),
# restored manually from your password manager / offline backup.
# This repo only manages ~/.ssh/config (non-secret) and the
# public keys in ssh/src/*.pub (also non-secret).
set -euo pipefail

function setup() {
  local ssh_dir="$HOME/.ssh"
  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"
  printf "\e[34m[INFO]\e[0m %s\n" "SSH dir ready at $ssh_dir (private keys are manual - see ssh/README.md)"
}

setup
unset setup
