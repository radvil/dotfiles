# kitty

terminal. cute 😼, fast, and does more than just run commands!
also: my main terminal. the other three are just backups at this point

## install

```sh
deno task install --source ../dotfiles kitty
```

| Source | Destination |
|---|---|
| `src/` | `~/.config/kitty` |

## the config

- `shell fish`, shell integration on (no-cursor)
- active theme is one `include` line in `kitty.conf` — currently `themes/dark/hahaha-dark.conf`, solarized-patched is kept commented right above it

## themes

39 theme files in `src/themes/dark/` + `src/themes/light/`. yes they're vendored on purpose — switching theme is editing one include line and works fully offline, no `kitten themes` download step. 188k total, not worth the hassle of generating them
