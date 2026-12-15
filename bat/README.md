# bat

like cat, but with wings 🦇💅

## install

```sh
deno task install --source ../dotfiles bat
```

| Source | Destination |
|---|---|
| `src/` | `~/.config/bat` |

package via pacman/dnf. cleanup removes `~/.config/bat`

## notes

- `cat` = `bat -p` everywhere (core aliases), the `-p` plain style lives in the alias not here
- the Nord syntax theme for git/delta is in [git config](../git/README.md), not here
