# core

the shared stuff both shells read. env vars + aliases, single source of truth so fish and bash don't drift apart.
no configs of its own — shells read these files straight from the repo via `$DOTFILES`

priority 0, installs first. its build step just drops the base packages (`git curl cargo eza fish cliphist ripgrep fd`) via dnf/pacman, and links + enables the cliphist watcher service (`src/systemd/user/cliphist-paste.service`, `wl-paste --watch cliphist store`) so clipboard history records itself for [`cpx`](../fzf/README.md)

## install

```sh
deno task install --source ../dotfiles core
```

## what's in here

```
src/env/global.env          all my env vars, one file for both shells
src/aliases/shared.aliases  ls=eza, cat=bat -p, x=exit, that stuff
src/aliases/fish.aliases    fish-only functions (lazyvim)
src/aliases/bash.aliases    bash-only aliases (lazyvim)
```

my actual rules for this folder are in [src/aliases/README.md](src/aliases/README.md) — short version:

- global.env: plain `key=value`, no quotes, **no eval anywhere**. only `$HOME` / `$PROJECTS` / `$DOTFILES` expand
- rename something? change `shared.aliases` AND fish's `99-abbr.fish` together or they'll split
- dangerous helpers keep the `__` prefix so i never fat-finger them
