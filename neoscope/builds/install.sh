#!/usr/bin/env bash
# Distro-agnostic logic (installer runs builds/<distro>.sh, which
# delegates here). Packages are handled by manifest.jsonc `builds`;
# this script only does the KDE/systemd session wiring.
set -euo pipefail

info() { printf '\033[1;34m[INFO]\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$1"; }

src_dir="$(realpath "$(dirname "${BASH_SOURCE[0]}")/../src")"

# Replace KRunner with neoscope (best-effort).
systemctl --user stop plasma-krunner.service || warn "could not stop plasma-krunner.service"
systemctl --user mask plasma-krunner.service || warn "could not mask plasma-krunner.service"

chmod +x "$src_dir/neoscope"
mkdir -p "$HOME/.config/systemd/user"
systemctl --user daemon-reload

# Installer builds run before the configs step copies the unit file
# in, so only enable now when it is already there (re-installs).
if [[ -f "$HOME/.config/systemd/user/neoscope.service" ]]; then
  systemctl --user enable --now neoscope.service ||
    warn "could not enable neoscope.service (enable manually: systemctl --user enable --now neoscope.service)"
else
  warn "neoscope.service not installed yet (configs step pending); after install run:"
  warn "  systemctl --user enable --now neoscope.service"
fi
info "KRunner disabled in favour of neoscope; bind a shortcut to: neoscope toggle"
