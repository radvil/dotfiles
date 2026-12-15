# neovim

lazyvim setup, customized to hell and back. same config tree linked to both `~/.config/nvim` and `~/.config/lazyvim` so plain `nvim` and the `lazyvim` shell command (NVIM_APPNAME=lazyvim) share everything but keep separate state/cache

## install

```sh
deno task install --source ../dotfiles neovim
```

packages on cachyos via paru; fedora equivalent is in `builds/fedora.sh` (coprs for neovim-nightly + shell-color-scripts)

| Source | Destination |
|---|---|
| `src/lazyvim/` | `~/.config/nvim` **and** `~/.config/lazyvim` |
| `assets/` | `~/.local/share/dotfiles/assets` (snippets) |

cleanup removes both appnames' config/state/cache + the assets link. rm -rf on the symlinks only kills the links, not the repo lol

## layout

```
src/lazyvim/
  init.lua              entry point
  lazyvim.json          which extras are on — this deciding everything
  lazy-lock.json        pinned plugins, leave it alone
  lua/config/           options / keymaps / autocmds
  lua/plugins/          specs split by area: nav, ui, lsp, editor, completion, colorscheme
  lua/xp/angular-muse.lua   my angular LSP + rename stuff. the one that won
  lua/utils.lua, lua/hi/    helpers
assets/snippets/      my snippet packs (all/, angular/)
```

## notes

- only `angular-muse` is wired in. the `angular-default` and `angular-gemini` experiments got deleted, they were just reference piles
- `lua/plugins/disabled.lua` is my toggle list — telescope/noice/which-key specs still exist there, they're just off. remove the entry, spec comes back
- extras files in `lua/plugins/extras/` that aren't in `lazyvim.json` are my dormant library. enabling one is one line. don't "clean them up" lol
- biome extra is OFF. i don't use biome. oxc/tsc/vtsls/typescript stay
- TODO(s) live in `src/lazyvim/README.md` like always
