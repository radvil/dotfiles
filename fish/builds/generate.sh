#!/usr/bin/env bash
# Generate fisher plugins + CLI completions into fish/src (the
# installer symlinks fish/src to ~/.config/fish, so generated
# files land in the live config). Best-effort: missing tools are
# skipped with a warning; this script never fails the install.
# Generated/materialized files are gitignored (see .gitignore).
set -uo pipefail

warn() { printf "\e[33m[WARN]\e[0m %s\n" "$1"; }
info() { printf "\e[34m[INFO]\e[0m %s\n" "$1"; }

src_dir="$(realpath "$(dirname "${BASH_SOURCE[0]}")/../src")"
mkdir -p "$src_dir/completions" "$src_dir/functions" "$src_dir/conf.d"

gen_completion() {
  local tool="$1" out="$2"
  shift 2
  if ! command -v "$tool" >/dev/null 2>&1; then
    warn "skipping $out ($tool not installed)"
    return 0
  fi
  if "$@" >"$src_dir/completions/$out" 2>/dev/null; then
    info "generated completions/$out ($tool)"
  else
    warn "failed generating completions/$out ($tool)"
    rm -f "$src_dir/completions/$out"
  fi
}

gen_completion deno deno.fish deno completions fish
gen_completion bun bun.fish bun completions
gen_completion copilot copilot.fish copilot completion fish
gen_completion nx nx.fish nx completion fish --stdout
# NOTE: completions/aisw.fish is vendored manually - the aisw CLI
# exposes no completion-generation command (checked 2026-12-15).

# Fisher plugins from fish_plugins, materialized by cloning each
# plugin repo and copying the same dirs fisher installs
# (functions/, completions/, conf.d/, themes/). Cloning into the
# repo tree is order-independent (installer builds run before the
# config symlink step) and avoids fisher's GitHub-API fetch path;
# fisher itself is installed, so `fisher update` works afterwards.
materialize_plugin() {
  local repo="$1" ref="$2"
  if ! command -v git >/dev/null 2>&1; then
    warn "skipping plugin $repo (git not installed)"
    return 0
  fi
  local tmpclone
  tmpclone="$(mktemp -d)"
  local clone_args=(clone -q --depth 1)
  [ "$ref" != "HEAD" ] && clone_args+=(--branch "$ref")
  if git "${clone_args[@]}" "https://github.com/$repo" "$tmpclone/plugin" 2>/dev/null; then
    local d
    for d in functions completions conf.d themes; do
      if [ -d "$tmpclone/plugin/$d" ]; then
        mkdir -p "$src_dir/$d"
        cp -R "$tmpclone/plugin/$d/." "$src_dir/$d/"
      fi
    done
    info "materialized plugin $repo ($ref)"
  else
    warn "failed materializing plugin $repo (offline?) - run 'fisher install $repo' manually after install"
  fi
  rm -rf "$tmpclone"
}

materialize_plugin jorgebucaran/fisher 4.4.8
materialize_plugin jorgebucaran/nvm.fish HEAD
