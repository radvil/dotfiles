# git

Git configuration: delta pager/decorations, lazygit, and the `lg`
tmux-popup helper.

## Install

```sh
deno task install --source ../dotfiles git
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | nobara: COPR `atim/lazygit` + `git delta lazygit` (dnf) · cachyos: `git git-delta lazygit` (pacman) |
| Configs | `src/gitconfig` → `~/.gitconfig`, `src/lazygit.yml` → `~/.config/lazygit/config.yml`, `src/bin/lg` → `~/.local/bin/lg` (symlinks; **not** forced — existing files are kept) |
| Cleanup | dnf-remove lazygit + COPR disable, remove config links (see Notes) |

## Layout

- `src/gitconfig` — user identity, `main` default branch, delta
  decoration/line-number styling (Nord syntax theme).
- `src/lazygit.yml` — lazygit config.
- `src/bin/lg` — runs lazygit; inside tmux with `--popup`, opens it
  in a tmux popup (90% × 90%).

## Notes

- Cleanup is distro-blind (installer schema limitation): the dnf
  lines fail harmlessly on Arch/CachyOS — remove lazygit via
  pacman there manually.
- Because configs are non-forced, a pre-existing `~/.gitconfig`
  is skipped at install; move it aside first if you want this
  component's version linked.
