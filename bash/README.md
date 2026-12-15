# bash

Bash configuration — the **fallback shell** (fish is primary, see
`../fish/README.md`). Kept working and minimal: no feature parity
beyond shared env + aliases.

## Install

```sh
deno task install --source ../dotfiles bash
```

Priority **1** (installs after `core`, before `fish`).

## What the installer does

| Kind | Detail |
|---|---|
| Packages | none (in manifest) |
| Configs | `src/bashrc` → `~/.bashrc`, `src/bashrc.d/` → `~/.bashrc.d/` (symlinks, forced) |
| Cleanup | `rm -rf ~/.bashrc.d ~/.bashrc` |

## Layout

`bashrc` itself only sources `/etc/bashrc` and then every fragment
in `~/.bashrc.d/` in lexical order. **Do not append tool blocks to
`bashrc`** — they duplicate and drift (this happened historically).

| Fragment | Purpose |
|---|---|
| `00-env.sh` | Loads `../core/src/env/global.env` (no eval), derives `$DOTFILES`, applies `PATH_EXTRA` (deduped, order-normalized) |
| `01-starship.sh` | Starship prompt (skipped inside distrobox) |
| `02-zoxide.sh` | zoxide init + Alt-M `zmux` binding (interactive only) |
| `10-deno.sh` | Deno env + bash completion (guarded) |
| `11-nvm.sh` | Upstream nvm sharing the fish version tree (`~/.local/share/nvm`) — manual `nvm use` |
| `12-pnpm.sh` | `PNPM_HOME` + PATH guard |
| `13-cargo.sh` | Rust cargo env (guarded) |
| `14-ng.sh` | Angular CLI completion (only if `ng` exists) |
| `99-aliases.sh` | Shared aliases from `../core/src/aliases/` |

## Notes

- Bash uses regular `alias` (no abbreviation equivalent) — accepted
  divergence from fish, documented in `../core/src/aliases/README.md`.
- Node in bash is upstream nvm (manual activation); fish auto-activates
  the default version. Both share one version tree.
