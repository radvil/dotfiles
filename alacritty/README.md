# alacritty

Alacritty terminal configuration. Alternate terminal — **kitty is the
primary** (see `../kitty/README.md`).

## Install

```sh
# from the dotfiles-installer repo:
deno task install --source ../dotfiles alacritty
deno task install --source ../dotfiles --dry-run alacritty   # preview
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | `alacritty` via pacman (arch) / paru (cachyos) / dnf (fedora, nobara) |
| Config | `src/alacritty.toml` → `~/.config/alacritty/alacritty.toml` (symlink, forced) |
| Cleanup | `rm -rf ~/.config/alacritty.toml` |

## Layout

- `src/alacritty.toml` — the whole config: fish as shell program
  (`/bin/fish`), JetBrainsMono Nerd Font 13pt, custom dark colors,
  live reload, blur.

## Notes

- `TERM` is forced to `xterm-256color` in `[env]` — inside tmux the
  outer `TERM` handling differs; see `../tmux/README.md`.
- No tabs/multiplexing by design; pair with tmux.
