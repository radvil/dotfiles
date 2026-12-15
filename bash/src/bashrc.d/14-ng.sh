#!/usr/bin/env bash
# shellcheck disable=SC1090

function setup() {
  # Angular CLI completion - only when ng exists (was unguarded in
  # bashrc and errored on every shell start without Angular CLI).
  if command -v ng >/dev/null 2>&1; then
    source <(ng completion script 2>/dev/null)
  fi
}

setup

unset setup
