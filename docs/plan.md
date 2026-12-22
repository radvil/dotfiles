# Neoscope Plugin Plan: tmux, Process Killer, Audio Sink

**Repo:** `/media/data/Projects/Personal/dotfiles` · **Component:** `neoscope/`
**Date:** 2026-12-23 · **Status:** PLAN ONLY
**Supersedes:** the previous dotfiles audit plan (completed; recoverable from git history).

Three new plugins, in build order (simplest first). All are pure
`neoscope/src/plugins/<id>/` work: no daemon or QML changes are expected
(if one turns out to need a new hook, that becomes its own discussed change).

Design rules shared by all three (from `neoscope/docs/plugin.md`):
prefix-triggered (`showWhen: "always"`), synchronous fast `search()` with a
short-lived cache, argv-only subprocess calls, crash-isolated, dormant with a
single warning when their tool is missing, and stub-command tests (never the
real session).

---

## 1. Audio Sink (`src/plugins/audio/`)

**Goal:** switch the default output device (speakers/headphones/HDMI).

**Trigger:** `sink` / `audio` (list all), `sink <words>` (filter by
description or device name). Bare prefix only lists.

**Data source (preferred → fallback):**

| Tool | Command | Notes |
|---|---|---|
| `pactl` (pipewire-pulse / pulseaudio) | `pactl -f json list sinks` | machine-readable; fall back to text parsing of `pactl list short sinks` + `pactl list sinks` for descriptions |
| `wpctl` (wireplumber) | `wpctl status` | text-only, messy parse — fallback only |

**Result model:** title = sink description (e.g. "Built-in Audio Analog
Stereo"); subtitle = `● default` marker + state (`RUNNING`/`SUSPENDED`) +
volume/mute; payload = `{name, index}`.

**Activation:**

| Input | Action |
|---|---|
| Enter | `pactl set-default-sink <name>` (and move existing streams: `pactl list short sink-inputs` → `pactl move-sink-input <id> <name>`) so music keeps playing on the new device |
| Alt+Enter | set default only (leave streams where they are) |
| `Ctrl+D` (`keybindings: {"mute": "Ctrl+D"}` + `handle_action`) | toggle mute for the selected sink (`pactl set-sink-mute <name> toggle`), stays open, list refreshes |

**Edge cases:** sinks appearing/disappearing (Bluetooth headphones) → cache
TTL 0.5 s; duplicate descriptions → disambiguate with index in subtitle;
no sinks → no result; `pactl` absent but `wpctl` present → use it; both
absent → dormant.

**Dependencies:** `pactl` (`pipewire-pulse`/`pulseaudio-utils`) or `wpctl`
(`wireplumber`). Documented as optional in `docs/plugin.md` §9 deps table.

---

## 2. Tmux (`src/plugins/tmux/`)

**Goal:** jump to (or manage) tmux sessions without leaving the overlay.

**Trigger:** `tmux` / `tm` (list all), `tmux <words>` (filter). Prefix only.

**Data source:** `tmux list-sessions -F` with a `\t`-separated format:
`#{session_name}\t#{session_windows}\t#{session_attached}\t#{session_activity}`
(activity = epoch, rendered as "3m ago"). Cache 0.5 s. If `$TMUX` is unset,
the command still works against the running server.

**Result model:** title = session name; subtitle = `2 windows · attached ·
last active 3m ago`; payload = `{name, attached}`.

**Activation:**

| Input | Action |
|---|---|
| Enter | inside tmux (`$TMUX` set): `tmux switch-client -t <name>` · outside: open terminal attached: `kitty tmux attach -t <name>` (kitty is the primary terminal; fall back to `$TERMINAL`, then `xdg-terminal-exec`) |
| Alt+Enter | always attach in a **new** terminal window (`kitty tmux attach -t <name>`) |
| `Ctrl+D` (`keybindings: {"delete": "Ctrl+D"}`) | `tmux kill-session -t <name>`; overlay stays open, refreshed. Subtitle advertises it. |

**Edge cases:** no server running → `tmux` exits non-zero → no results (no
error spam); session names with spaces handled by argv lists; killing the
session you're attached from is tmux's own concern (it refuses/behaves per
tmux rules); never kill by index, always by exact name.

**Dependencies:** `tmux` (and a terminal for attach). Dormant without it.

---

## 3. Process Killer (`src/plugins/process/`)

**Goal:** find and terminate a misbehaving user process.

**Trigger:** `ps` / `kill` (top processes by CPU), `ps <words>` (filter by
command name / full args). Prefix only.

**Data source:** `ps -u "$USER" -o pid=,ppid=,pcpu=,pmem=,comm=,args= --sort=-pcpu`
(procps-ng, universal). Parse rows; cache 0.5 s.

**Safety model (this plugin is destructive by design):**

- Only the current user's processes (`-u "$USER"`), so nothing system-wide can
  be hit by accident.
- **Exclude self and ancestors**: the daemon PID, its parents, and any process
  whose command matches `neoscope` (never offer the launcher itself).
- **Exclude PID 1 / kernel threads** (`comm` empty or pid 1).
- Show `PID · %CPU · %MEM` plus the full command line in the subtitle, so the
  target is unambiguous before acting.

**Result model:** title = `comm` (e.g. `firefox`); subtitle =
`pid 12345 · 42.1% cpu · 1.2% mem · <args, elided>`; payload = `{pid, comm}`.

**Activation:**

| Input | Action |
|---|---|
| Enter | `SIGTERM` (`os.kill(pid, signal.SIGTERM)`) — graceful, overlay hides |
| Alt+Enter | `SIGKILL` (`SIGKILL`) for stubborn processes; subtitle for the row notes it |
| `Ctrl+D` (`keybindings: {"refresh": "Ctrl+D"}`) | optional: re-scan without leaving the overlay (or drop this if Ctrl+D is better spent elsewhere) |

`PermissionError`/`ProcessLookupError` → warning log, no crash.

**Edge cases:** process exits between listing and killing (ignore
`ProcessLookupError`); zombie processes; duplicate `comm` values (pid
disambiguates); a `ps` that sorts differently across distros (we rely only on
the `-o` fields, not column order of the default output).

**Dependencies:** `ps` (procps-ng, effectively universal). No extra package.

---

## 4. Common work items

Per plugin:

1. `plugin.json` (id = dir name, description, icon + `searchBarIcon`,
   `showWhen: "always"`, `keybindings` where used) and `plugin.py`.
2. An SVG icon in the plugin dir (`audio.svg` speaker/wave, `tmux.svg`
   terminal/session, `process.svg` activity/cpu).
3. `neoscope/src/config.json` → `"plugins": {"<id>": {"enabled": true}}`.
4. `neoscope/docs/plugin.md`: a `§9x` section (trigger table, data source,
   activation, edge cases, dependency row in the §9 dependency table).
5. `neoscope/README.md`: one sentence in the Plugins paragraph.
6. Stub-command test (`/tmp`-style harness, like cliphist/busctl/browser
   tests): prefix matrix, filtering, activation argv recorded by the stub,
   `handle_action` where declared, dormancy without the tool, icon render.
7. Verification per plugin: `py_compile`, `pyright`, `ruff` clean; full
   existing suite still green; `neoscope reload` then a sandbox daemon run.

## 5. Order & rough sizes

| # | Plugin | Size | Why this order |
|---|---|---|---|
| 1 | Audio Sink | ~180 lines | single `pactl` source, one write action + optional mute |
| 2 | Tmux | ~170 lines | read + two launch modes (switch vs attach) + delete binding |
| 3 | Process Killer | ~160 lines | needs the most care (safety exclusions), smallest surface |

## 6. Acceptance criteria

- `sink`, `tmux`, `ps` list their resources; `<prefix> <words>` filters.
- Enter performs the primary action; Alt+Enter the secondary; `Ctrl+D` the
  advertised plugin action where defined.
- Each plugin yields nothing (no traceback, at most one warning) when its
  tool is missing.
- No test ever touches the real audio device, tmux session, or a real
  process: stubs only.
- `pyright src/neo-search src/backend src/plugins/<id>` and
  `ruff check src/neo-search src/backend src/plugins/<id>` are clean.
