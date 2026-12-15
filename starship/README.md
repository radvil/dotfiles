# starship

the minimal, blazing-fast customizable prompt for any shell!
priority 3 — installs after fish, because this component owns the fish integration file

## install

```sh
deno task install --source ../dotfiles starship
```

package via pacman/dnf. no curl|sh installer nonsense anymore, starship is in the official repos

| Source | Destination |
|---|---|
| `src/` | `~/.config/starship` |
| `src/starship.fish` | `~/.config/fish/conf.d/01-starship.fish` |

## the prompt

powerline segments: username → directory → git branch/status → languages → docker → time, then the ❯ on the next line, no blank line before it (add_newline off, i hate that gap). Documents/Downloads/Music/Pictures get icon substitutions

## notes

- that second symlink is the whole point of the priority: `~/.config/fish` is the fish component's dir, so starship has to install after it. and `fish/src/conf.d/01-starship.fish` is gitignored — it's created here, it doesn't belong to the fish folder
- `starship.fish` just sets `STARSHIP_CONFIG` to the repo toml and inits. in distrobox it also fires fastfetch
- bash side is [bash's 01-starship.sh](../bash/README.md) — except bash skips starship inside distrobox. old habit, whatever
