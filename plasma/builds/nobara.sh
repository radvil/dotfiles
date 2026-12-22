#!/usr/bin/env bash
# Distro entry point (installer runs builds/<distro>.sh):
# restore configs + assets via the distro-agnostic tools script.
set -euo pipefail
installer="$(realpath "$(dirname "${BASH_SOURCE[0]}")/../scripts/plasma-tools.sh")"
bash "$installer" --restore-all
