#!/usr/bin/env bash
# Distro entry point (installer runs builds/<distro>.sh):
# all distros share the distro-agnostic generator.
set -euo pipefail
installer="$(realpath "$(dirname "${BASH_SOURCE[0]}")/generate.sh")"
chmod +x "$installer"
bash "$installer"
