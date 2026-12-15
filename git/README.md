# git

all of my git modules & configs

## install

```sh
deno task install --source ../dotfiles git
```

packages: `git delta lazygit` (nobara via the atim copr, cachyos via pacman)

| Source | Destination |
|---|---|
| `src/gitconfig` | `~/.gitconfig` |
| `src/lazygit.yml` | `~/.config/lazygit/config.yml` |
| `src/bin/lg` | `~/.local/bin/lg` |

## what's in the config

- delta as pager, decorations on, line numbers, nord syntax theme, side-by-side off because i like seeing the whole diff
- default branch `main`, my name/email — yeah it's committed, it's not a secret lol
- `lg` = lazygit, and inside tmux `lg --popup` opens it as a tmux popup instead of taking over the pane

## notes

- these symlinks are **not** forced. if you already have a `~/.gitconfig` the installer skips it — move yours aside first if you want mine linked
- cleanup runs dnf commands even on arch (installer cleanup is distro-blind, known limitation). fails harmlessly, remove lazygit with pacman manually there
