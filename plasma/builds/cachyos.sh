#!/usr/bin/env bash
# Distro entry point (installer runs builds/<distro>.sh):
# cachyos shares the nobara restore (same KDE/SDDM paths).
set -euo pipefail
installer="$(realpath "$(dirname "${BASH_SOURCE[0]}")/nobara.sh")"
bash "$installer"
