# tmux

tmux configuration with TPM-managed plugins. Fish is the default
shell; sessions are usually driven via `zmux` (see `../fzf/README.md`).

## Install

```sh
deno task install --source ../dotfiles tmux
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | `tmux` via pacman (cachyos) / dnf (nobara) |
| Build step | `builds/<distro>.sh` → `builds/fedora.sh`: clones TPM **once** (never wipes existing plugins); sources config + installs plugins only if a tmux server is running |
| Config | `src/tmux.conf` → `~/.tmux.conf` (symlink, forced) |
| Cleanup | `rm -rf ~/.tmux ~/.tmux.conf` |

## Layout

- `src/tmux.conf` — the whole config:
  - fish default shell, mouse, vi copy-mode, top status bar
  - pane navigation (`h/j/k/l`, resize arrows), `b`/`C-b` last-session switch
  - copy yank via `wl-copy || xclip` (Wayland first)
  - passthrough for image rendering (nvim/yazi), `TERM`/`TERM_PROGRAM` update-environment
  - TPM plugins: `kopi-mana-tmux`, `vim-splits-tmux`, `tmux-prefix-highlight`

## Notes

- Reload config with `prefix + R`.
- Plugin updates happen through TPM itself (`prefix + I/U`); the
  build step only bootstraps TPM on first install.
