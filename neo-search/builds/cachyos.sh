#!/usr/bin/env bash
# Distro entry point (installer runs builds/<distro>.sh):
# all distros share the distro-agnostic installer.
set -euo pipefail
installer="$(realpath "$(dirname "${BASH_SOURCE[0]}")/install.sh")"
bash "$installer"
