# aliases + env rules

how the shared shell stuff works. short version: one place for intent, each shell does its thing with it

| kind of thing | fish | bash | for |
|---|---|---|---|
| rename (`ls` → `eza`) | abbreviation | alias from `shared.aliases` | pure renames |
| has logic / takes args | function (`fish.aliases`) | alias/function (`bash.aliases`) | `lazyvim`, the `__` helpers |
| literal alias | rarely | rarely | only when i don't want expansion |

rules i actually follow:

- fish: abbreviations in `fish/src/conf.d/99-abbr.fish`, functions for logic. no more parsing alias files with string splits at startup, that was fragile as hell
- bash: `shared.aliases` parsed by `99-aliases.sh`, keys validated. bash has no abbreviations, that's fine, it's the backup shell
- rename something = change `shared.aliases` **and** `99-abbr.fish` together. forget once, split forever
- dangerous stuff keeps the `__` prefix (`__purge-nvim-cache`, `__sync-local-time`) so past-me never fat-fingers it

## global.env format

plain `key=value`, `#` comments, no quotes, **no eval anywhere** (both loaders used to eval it. never again)

- only these expand: `$HOME`, `$PROJECTS`, `$DOTFILES` (+ `${...}` forms), in order, so later lines can use earlier ones
- `DOTFILES` in the file is ignored — each shell derives it from where the repo actually is
- `PATH_EXTRA` = space-separated, first = highest priority
- keys have to be valid identifiers or the line is dropped
