#!/usr/bin/env bash

# Load core/src/env/global.env WITHOUT eval: only allow-listed
# references ($HOME, $PROJECTS, $DOTFILES, ${...} forms) expand.
# Mirrors fish/src/conf.d/00-env.fish. DOTFILES is derived from
# this fragment's real location and wins over global.env's copy.
src_dir="$(realpath "$(dirname "${BASH_SOURCE[0]}")/../../../core/src")"
env_file="$src_dir/env/global.env"
DOTFILES="$(realpath "$src_dir/../..")"
export DOTFILES

expand_known_vars() {
  local expanded="$1" var val
  for var in HOME PROJECTS DOTFILES; do
    val="${!var:-}"
    expanded="${expanded//\$$var/$val}"
    expanded="${expanded//\$\{$var\}/$val}"
  done
  printf '%s' "$expanded"
}

if [ -f "$env_file" ]; then
  while IFS='=' read -r key value; do
    [[ -z "$key" || "$key" =~ ^[[:space:]]*# ]] && continue
    [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    case "$key" in
    DOTFILES) continue ;;
    PATH_EXTRA)
      read -ra PATH_EXTRA_ARR <<<"$value"
      ;;
    *)
      export "$key=$(expand_known_vars "$value")"
      ;;
    esac
  done <"$env_file"
fi

# PATH_EXTRA entries, highest priority first, no duplicates
# (iterate in reverse so the first listed entry ends up first in PATH)
if [ "${#PATH_EXTRA_ARR[@]}" -gt 0 ]; then
  for ((idx = ${#PATH_EXTRA_ARR[@]} - 1; idx >= 0; idx--)); do
    raw_dir="${PATH_EXTRA_ARR[idx]}"
    dir="$(expand_known_vars "$raw_dir")"
    if [ -d "$dir" ]; then
      case ":$PATH:" in
      *":$dir:"*) ;;
      *) PATH="$dir:$PATH" ;;
      esac
    fi
  done
  export PATH
fi

# Normalize PATH: drop duplicates inherited from the parent
# environment, preserving first-occurrence order (mirrors
# fish/src/conf.d/00-path.fish).
declare -A _path_seen=()
_path_normalized=""
IFS=':' read -ra _path_parts <<<"$PATH"
for _path_part in "${_path_parts[@]}"; do
  if [[ -z "${_path_seen[$_path_part]+x}" ]]; then
    _path_seen["$_path_part"]=1
    _path_normalized="${_path_normalized:+$_path_normalized:}$_path_part"
  fi
done
export PATH="$_path_normalized"
unset _path_seen _path_normalized _path_parts _path_part

unset src_dir env_file
unset -f expand_known_vars
