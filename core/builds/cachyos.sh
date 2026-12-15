#!/usr/bin/env bash
set -euo pipefail

sudo pacman -S git curl cargo eza fish cliphist ripgrep fd --noconfirm

# cliphist watcher: record Wayland selections so `cpx` has history to pick from
service_src="$(dirname "${BASH_SOURCE[0]}")/../src/systemd/user/cliphist-paste.service"
if [[ -f "$service_src" ]]; then
  mkdir -p "$HOME/.config/systemd/user"
  ln -sf "$service_src" "$HOME/.config/systemd/user/cliphist-paste.service"
  systemctl --user daemon-reload || true
  systemctl --user enable cliphist-paste.service || true
fi
