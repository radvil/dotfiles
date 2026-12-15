# neovim

LazyVim-based Neovim configuration, linked under **both** appnames
so `nvim` and `NVIM_APPNAME=lazyvim nvim` (the `lazyvim` shell
command) share one config tree with separate state/cache.

## Install

```sh
deno task install --source ../dotfiles neovim
```

## What the installer does

| Kind | Detail |
|---|---|
| Packages | cachyos: `git ripgrep fd-find hub neovim shell-color-scripts-git` (paru) — see `builds/fedora.sh` for the dnf/COPR equivalent |
| Configs | `src/lazyvim/` → `~/.config/nvim` **and** `~/.config/lazyvim` (both symlinks, forced); `assets/` → `~/.local/share/dotfiles/assets` (snippets, optional) |
| Cleanup | removes both appname config/state/cache dirs + the assets link |

## Layout

```
src/lazyvim/
  init.lua, lazy-lock.json, lazyvim.json   entry point, pinned plugins, enabled extras
  lua/config/        options, keymaps, autocmds, lazy setup
  lua/plugins/       specs by area: nav/ ui/ lsp/ editor/
                     completion/ colorscheme/ extras/ misc/
  lua/xp/angular-muse.lua   custom Angular LSP/rename logic (the wired variant)
  lua/utils.lua, lua/hi/
assets/snippets/     VSCode-format snippets (all/, angular/)
```

## Notes

- Only `xp/angular-muse.lua` is wired in (`plugins/extras/lang/angular.lua`
  requires it); the earlier `angular-default`/`angular-gemini`
  experiments were removed as dead code.
- `lua/plugins/disabled.lua` is the toggle list for specs that exist
  but are turned off (telescope, noice, which-key) — removing an
  entry there re-enables that spec file.
- Dormant `lua/plugins/extras/**` files not listed in `lazyvim.json`
  extras are an intentional ready-to-enable library (zero runtime cost).
- Biome extra is **not** enabled (owner doesn't use biome);
  typescript/oxc/tsc/vtsls extras are.
- Deep Neovim audit/refactor (picker or statusline consolidation)
  was intentionally deferred — see `../docs/plan.md` §9.
