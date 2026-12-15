# core

Shared foundation for both shells: environment variables and alias
definitions. This component has **no configs of its own** — the
shells read these files directly from the repo checkout via
`$DOTFILES`. Priority **0** (installs first; its build step lays
down the base packages everything else assumes).

## Install

```sh
deno task install --source ../dotfiles core
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | `git curl cargo eza fish` — dnf (fedora, nobara via `builds/nobara.sh` delegate) / pacman (cachyos, arch via delegate) |
| Configs | none |
| Cleanup | none |

## Layout

```
src/env/global.env          key=value env vars, single source for fish + bash
src/aliases/shared.aliases  renames valid in both shells (ls=eza, cat=bat -p, ...)
src/aliases/fish.aliases    fish-only functions (lazyvim)
src/aliases/bash.aliases    bash-only aliases (lazyvim)
src/aliases/README.md       alias/env policy - read this before editing
```

## Rules (details in `src/aliases/README.md`)

- `global.env`: no quoting, no eval anywhere. Only `$HOME`,
  `$PROJECTS`, `$DOTFILES` references expand (allow-list, sequential).
  `DOTFILES` in the file is ignored — each shell derives it from the
  repo path. `PATH_EXTRA` is the priority-ordered extra PATH list.
- Renames live in `shared.aliases` (bash) **and** `fish/src/conf.d/99-abbr.fish`
  (fish abbreviations) — change both together.
- Destructive helpers keep the `__` prefix in both shells.
