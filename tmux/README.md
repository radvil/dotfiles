# tmux

why open 5 terminals when i am 5 terminals

## install

```sh
deno task install --source ../dotfiles tmux
```

| Source | Destination |
|---|---|
| `src/tmux.conf` | `~/.tmux.conf` |

build step clones TPM once (it used to `rm -rf` all plugins on every reinstall, genius move) and only touches a running server — no server, no errors

## the config

- fish is the default shell, mouse on, vi copy mode, status bar on top
- `h/j/k/l` panes, arrows resize, `b` flips to last session
- yank goes `wl-copy || xclip` — wayland first, xclip was never gonna work on KDE lol
- passthrough on for images (nvim/yazi), plugins are kopi-mana-tmux, vim-splits-tmux, prefix-highlight

`prefix + R` reloads the config. sessions themselves i mostly drive through [zmux](../fzf/README.md)
