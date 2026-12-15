#!/usr/bin/env bash
set -euo pipefail
installer="$(realpath "$(dirname "${BASH_SOURCE[0]}")/cachyos.sh")"
chmod +x "$installer"
bash "$installer"
