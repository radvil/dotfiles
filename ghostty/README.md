# ghostty

terminal with style. alternate tho — [kitty](../kitty/README.md) is my main

## install

```sh
deno task install --source ../dotfiles ghostty
```

package via the `scottames/ghostty` copr on fedora/nobara, pacman on cachyos

| Source | Destination |
|---|---|
| `src/ghostty/` | `~/.config/ghostty` |

yes it's nested (`src/ghostty/config`). ghostty wants a directory called ghostty containing a file called config, so that's what it gets

## the config

- Atom theme, 86% opacity + blur, JetBrainsMono 13
- fish via `initial-command`
- `shell-integration = fish` is commented out right now — known TODO, needs an actual ghostty binary around to test against before i flip it
