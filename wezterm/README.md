# wezterm

alternate terminal, [kitty](../kitty/README.md) is my main. this one just sits here being a backup option

## install

```sh
deno task install --source ../dotfiles wezterm
```

| Source | Destination |
|---|---|
| `src/` | `~/.config/wezterm` |

package via pacman/dnf

## the config

- `src/wezterm.lua` — main thing, config_builder style, JetBrainsMono, my own key set (defaults disabled because half of them collide with tmux/nvim)
- `src/appearance.lua` — the appearance bits it pulls in

fun fact: this folder had no manifest for ages so the installer silently skipped it every single time. it has one now
