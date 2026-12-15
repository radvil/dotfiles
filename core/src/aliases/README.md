# Aliases policy (fish-primary, bash fallback)

Single source of *intent*, different mechanism per shell:

| Kind | Fish | Bash | Use for |
|---|---|---|---|
| Pure rename / expansion | `abbr --add --position command` | `alias` (from `shared.aliases`) | `ls→eza`, `cat→bat -p`, `x→exit`, … |
| Logic / arguments | function (`fish.aliases`) | alias or function (`bash.aliases`) | `lazyvim`, destructive helpers |
| Literal alias | rarely | rarely | only when expansion is unwanted |

Rules:

- **Fish:** abbreviations (`fish/src/conf.d/99-abbr.fish`) for renames,
  functions for anything with logic. No more string-split parsing of
  alias files at startup. Interactive-only where it matters.
- **Bash:** `shared.aliases` is parsed by `bashrc.d/99-aliases.sh`
  (validated keys only); fish-only equivalents live in `fish.aliases`,
  bash-only in `bash.aliases`.
- Destructive/system helpers keep the `__` prefix (`__purge-nvim-cache`,
  `__sync-local-time`, …) in both shells — greppable, never mistyped.
- Renames must stay in sync: change `shared.aliases` **and**
  `99-abbr.fish` together (bash reads the former, fish the latter).
- Bash divergence is accepted: bash keeps `alias`, no abbr equivalent.

## Env file format (`core/src/env/global.env`)

`key=value` lines, `#` comments, no quoting, no `eval` anywhere.
Values may reference `$HOME`, `$PROJECTS`, `$DOTFILES` (and `${…}`
forms) — expanded by an allow-list in both shells' env loaders,
sequentially, so later lines can use earlier ones. `DOTFILES` in the
file is ignored: each shell derives it from the repo path.
`PATH_EXTRA` is a space-separated, priority-ordered path list.
