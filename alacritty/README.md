# alacritty

terminal. no tabs, no fluff — just speed.
alternate terminal tho, kitty is my main ([kitty README](../kitty/README.md))

## install

```sh
deno task install --source ../dotfiles alacritty
```

| Source | Destination |
|---|---|
| `src/alacritty.toml` | `~/.config/alacritty/alacritty.toml` |

package via pacman/paru/dnf depending on distro. cleanup removes `~/.config/alacritty`

## the config

- shell is `/bin/fish`, don't touch that unless fish moves
- JetBrainsMono Nerd Font 13, custom dark colors, live reload on
- `TERM=xterm-256color` forced in `[env]` — inside tmux that's the tmux README's problem lol

no tabs by design. tmux does that job
