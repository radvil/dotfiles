#!/usr/bin/env bash
# Core packages only. Fisher/nvm bootstrapping used to live here;
# it now belongs to the fish component (fish/builds/generate.sh),
# which runs at the right priority and writes into the repo tree.
set -euo pipefail

sudo dnf install -y git curl cargo eza fish
