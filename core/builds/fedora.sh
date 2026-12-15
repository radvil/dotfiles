#!/usr/bin/env bash
# Core packages only. Fisher/nvm bootstrapping used to live here;
# it now belongs to the fish component (fish/builds/generate.sh),
# which runs at the right priority and writes into the repo tree.
set -euo pipefail

sudo dnf install -y git curl cargo eza fish cliphist ripgrep fd-find

# cliphist watcher: record Wayland selections so `cpx` has history to pick from
service_src="$(dirname "${BASH_SOURCE[0]}")/../src/systemd/user/cliphist-paste.service"
if [[ -f "$service_src" ]]; then
  mkdir -p "$HOME/.config/systemd/user"
  ln -sf "$service_src" "$HOME/.config/systemd/user/cliphist-paste.service"
  systemctl --user daemon-reload || true
  systemctl --user enable cliphist-paste.service || true
fi
