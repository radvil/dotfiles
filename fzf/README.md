# fzf

fzf-driven session/key helpers installed as `~/.local/bin` scripts.
This component ships **no config files** — only the helper binaries
and their package dependencies. (fzf itself is used bare; shell
integration comes from zoxide/fzf defaults in the shells.)

## Install

```sh
deno task install --source ../dotfiles fzf
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | nobara: `fzf fzf-tmux tmux zoxide` (dnf) · cachyos: `fzf tmux zoxide` (paru) — no fedora/arch entries yet |
| Configs | `src/bin/zmux`, `src/bin/ssh-use`, `src/bin/__tmux_session` → `~/.local/bin/<name>` (symlinks, forced) |
| Cleanup | removes those three `~/.local/bin` links |

## Layout / helpers

| Script | What it does |
|---|---|
| `zmux` | Picks a directory via `zoxide query -i`, opens/switches a tmux session for it (Alt-M in fish/bash) |
| `__tmux_session` | Session create/attach/switch logic shared by `zmux`; optional 2nd arg `nvim` starts nvim in the session |
| `ssh-use` | fzf-picks a profile from `$SSH_PROFILES`, resets ssh-agent, `ssh-add` that key |

## Notes

- `ssh-use` depends on `$SSH_PROFILES` from `../core/src/env/global.env`
  and private keys in `~/.ssh/` (never in this repo — see `../ssh/README.md`).
- `~/.local/bin` must be on PATH (it is, via `PATH_EXTRA`).
