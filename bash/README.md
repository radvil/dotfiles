# bash

i've been scripting since before you were installed.
fallback shell btw — fish is the daily driver ([fish README](../fish/README.md)). bash just needs to work, not be fancy

## install

```sh
deno task install --source ../dotfiles bash
```

priority 1, right after core

| Source | Destination |
|---|---|
| `src/bashrc` | `~/.bashrc` |
| `src/bashrc.d/` | `~/.bashrc.d/` |

## how it's laid out

`bashrc` does almost nothing anymore: `/etc/bashrc`, then sources everything in `bashrc.d/` in order. that's it. **don't append tool blocks to bashrc** — i did that before, they duplicated and drifted everywhere. fragments only:

- `00-env` — core env, `PATH_EXTRA`, derives `$DOTFILES`
- `01-starship` — prompt (skips starship inside distrobox, old habit)
- `02-zoxide` — zoxide + alt-m zmux
- `10-deno` / `11-nvm` / `12-pnpm` / `13-cargo` / `14-ng` — tools, all guarded so missing tools don't spam errors
- `99-aliases` — shared aliases from core

## notes

- bash gets plain `alias`, fish gets abbreviations. no abbr equivalent in bash, accepted divergence
- nvm in bash is manual (`nvm use`), fish auto-switches. same version tree tho: `~/.local/share/nvm`
