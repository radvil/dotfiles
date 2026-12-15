# fzf

when you need to find a file, but you're too lazy to type the full name

no fzf config in here actually — just my little helper scripts that land in `~/.local/bin`

## install

```sh
deno task install --source ../dotfiles fzf
```

packages: nobara gets `fzf fzf-tmux tmux zoxide`, cachyos gets `fzf tmux zoxide` via paru. fedora/arch entries don't exist yet, whatever

| Source | Destination |
|---|---|
| `src/bin/zmux` | `~/.local/bin/zmux` |
| `src/bin/ssh-use` | `~/.local/bin/ssh-use` |
| `src/bin/__tmux_session` | `~/.local/bin/__tmux_session` |
| `src/bin/cpx` | `~/.local/bin/cpx` |

## the helpers

- **zmux** — zoxide picker → tmux session for that dir. alt-m everywhere. optional `nvim` arg opens nvim inside instead
- **\_\_tmux_session** — the actual create/attach/switch logic zmux calls
- **ssh-use** — fzf over `$SSH_PROFILES`, resets ssh-agent, adds the picked key. keys themselves live in `~/.ssh`, never in this repo ([ssh README](../ssh/README.md))
- **cpx** — clipboard history picker. cliphist list → inline fzf (popup broke keys + theme, never again lol) → Enter copies the entry with `wl-copy`, esc touches nothing. `cpx <pattern>` pre-filters history with rg first. made to be called from inside nvim (`:terminal cpx`). history itself is recorded by the cliphist watcher service in [core](../core/README.md)
