# bat

[`bat`](https://github.com/sharkdp/bat) pager configuration.
`cat` is aliased to `bat -p` in both shells (see `../core/README.md`).

## Install

```sh
deno task install --source ../dotfiles bat
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | `bat` via pacman (arch, cachyos) / dnf (fedora, nobara) |
| Config | `src/` → `~/.config/bat` (symlink, forced) |
| Cleanup | `rm -rf ~/.config/bat` |

## Layout

- `src/config` — bat's own config file (theme/options passed on
  every invocation; `-p` plain style comes from the shell alias).

## Notes

- Syntax highlighting themes for git/delta are configured in
  `../git/src/gitconfig` (`syntax-theme = Nord`), not here.
