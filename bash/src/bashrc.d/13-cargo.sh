#!/usr/bin/env bash
# shellcheck disable=SC1090

function setup() {
  local cargo_env="$HOME/.cargo/env"
  [ -s "$cargo_env" ] && . "$cargo_env"
}

setup

unset setup
