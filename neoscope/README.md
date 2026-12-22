# neoscope

An **Omarchy-inspired instant search launcher** for **KDE Plasma 6** (Nobara / Fedora, with manifests also covering Arch / CachyOS).  
It runs as a lightweight Python + PyQt6/QML daemon with a UNIX socket IPC layer, live KDE `kdeglobals` color-scheme syncing, built-in JSON colorschemes, and a buffered keystroke flow inspired by `omarchy-instant-search`.

---

## Features

- **Instant app launcher** indexing `.desktop` files across standard XDG application directories.
- **Plugin system** for extra search sources (Google, Calculator, Converter, Color, Emoji, YouTube, Clipboard, Window) with manifests, per-plugin keybindings, search-bar icon hijack, and cache-clearing hooks. See [`docs/plugin.md`](docs/plugin.md).
- **System colorscheme tracking** by default (`followSystem: true`), watching `~/.config/kdeglobals` for live Plasma theme changes.
- **Built-in colorschemes** stored as editable JSON files (`tokyonight`, `catppuccin`, `gruvbox`, `nord`, `rosepine`, `hackerman`, `solarized-glass`), cycled with `Ctrl+H` / `Ctrl+L`. Colors accept 8-digit `#AARRGGBB` hex, so themes can be translucent (`solarized-glass` is).
- **CLI colorscheme, cache & IPC control** (`set-colorscheme`, `follow-system`, `reload`, `clear-cache`, `open`, `toggle`, `hide`, `buffer-key`, `flush`).
- **Race-free keystroke buffering** while the overlay opens, with a configurable safety timeout (`bufferTimeoutMs`).
- **Dotfiles-friendly** path resolution (automatically follows symlinks, with optional `NEO_SCOPE_DIR` override).

---

## Dependencies

### Required

| Dependency | Why | Install |
| --- | --- | --- |
| Python 3.10+ | runtime | distro package |
| PyQt6 + Qt6 QML runtime | daemon/overlay (`QQmlApplicationEngine`) | `sudo dnf install python3-pyqt6` (Nobara/Fedora) · `sudo pacman -S python-pyqt6` (Arch/CachyOS) |
| systemd user session | `neoscope.service` unit | present by default |

On distros that split QML modules out, install the Qt6 declarative module too
(Fedora: `qt6-qtdeclarative`, Arch: `qt6-declarative`) if the daemon fails to
load `Main.qml`.

### Recommended

- **KDE Plasma 6** — the target desktop: live palette sync from
  `~/.config/kdeglobals` (falls back to defaults elsewhere).

Verify the import:

```bash
python3 -c "from PyQt6.QtCore import QObject; print('PyQt6 OK')"
```

**Plugin dependencies** (clipboard tools, `cliphist`, KWin/`busctl`,
default browser, network for currency rates) are documented per plugin in
[`docs/plugin.md` §9](docs/plugin.md) — each plugin stays dormant instead of
breaking the daemon when its dependency is missing.

---

## Directory Layout

Everything lives in this dotfiles component (`neoscope/`):

```text
neoscope/src/
├── neoscope                  # Entry index: wires sys.path, calls backend.cli
├── backend/                    # All daemon/CLI logic (see below)
│   ├── paths.py                #   BASE_DIR, config/plugin/ui dirs, socket paths
│   ├── config.py               #   config.json load/save, colorschemes
│   ├── palette.py              #   kdeglobals -> palette
│   ├── apps.py                 #   .desktop application index
│   ├── plugins.py              #   plugin discovery/validation/normalisation
│   ├── ipc.py                  #   UNIX-socket IPC client
│   ├── daemon.py               #   Qt/QML daemon (Backend, icon provider)
│   └── cli.py                  #   argparse entry point
├── config.json                 # Main configuration
├── colorschemes/               # tokyonight, catppuccin, gruvbox, nord, ...
├── plugins/                    # One directory per plugin (manifest + plugin.py)
├── ui/
│   ├── Main.qml                # Frameless overlay window/state/geometry
│   └── components/             # Theme, SearchPanel, ResultsPanel, ResultRow
└── neoscope.service          # systemd --user unit (copied on install)
```

Runtime files are kept out of your dotfiles directory under `$XDG_RUNTIME_DIR`:

- Socket: `$XDG_RUNTIME_DIR/neoscope.sock`
- Buffer file: `$XDG_RUNTIME_DIR/neoscope-buffer`
- Color swatch cache: `$XDG_RUNTIME_DIR/neoscope-color-swatches/` (cleared by `neoscope clear-cache`)
- Currency rates are memory-only (fetched in the background, never written to disk)

---

## Installation & Symlinking

1. Make the script executable and symlink it into `~/.local/bin`:

   ```bash
   chmod +x "$DOTFILES/src/neoscope"
   mkdir -p ~/.local/bin
   ln -sf "$DOTFILES/src/neoscope" ~/.local/bin/neoscope
   ```

2. Paths resolve automatically (`backend/paths.py`): the entry index puts
   its own directory on `sys.path` so the `backend` package imports even
   through the symlink, and the data root is:

   ```python
   CODE_DIR = Path(__file__).resolve().parent.parent   # .../neoscope/src
   BASE_DIR = Path(os.environ.get("NEO_SCOPE_DIR", CODE_DIR))
   ```

   You **do not** need to set `NEO_SCOPE_DIR`. It only overrides the
   *data* root (`config.json`, `colorschemes/`, `plugins/`, `ui/`) if you
   want those loaded from a different folder; code always comes from
   next to the entry file.

---

## Configuration

### `config.json`

```json
{
  "followSystem": true,
  "activeColorscheme": "tokyonight",
  "bufferTimeoutMs": 2000,
  "maxResults": 12,
  "searchPosition": "center",
  "plugins": {
    "google": { "enabled": true },
    "converter": { "enabled": true }
  }
}
```

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `followSystem` | boolean | `true` | When `true`, follows KDE's active colors in `~/.config/kdeglobals`. When `false`, uses `activeColorscheme`. |
| `activeColorscheme` | string | `"tokyonight"` | Filename stem (without `.json`) of the active palette inside `colorschemes/`. |
| `bufferTimeoutMs` | integer | `2000` | Safety timeout (ms) before buffered keystrokes are automatically flushed. |
| `maxResults` | integer | `12` | Maximum number of app results shown in the launcher list. |
| `searchPosition` | string | `"center"` | Search-bar anchor: `"top"`, `"center"`, or `"bottom"`. The window geometry is fixed (full-height, pinned), so the bar never moves while searching. Results grow downward from the bar, except at `"bottom"` (and when they'd overflow at `"center"` on short screens) where they grow upward above it. Apply changes with `neoscope reload`. |
| `plugins` | object | `{}` | Per-plugin overrides, e.g. `{"google": {"enabled": false}}`. `enabled` here wins over the plugin manifest's shipped default. Apply with `neoscope reload`. |

Invalid values are coerced to safe defaults on load (bad JSON is logged and ignored, unknown `searchPosition` becomes `"center"`, a non-object `plugins` becomes `{}`).

### Colorschemes (`colorschemes/*.json`)

Each theme is a simple JSON file containing hex colors:

```json
{
  "name": "tokyonight",
  "bg": "#1a1b26",
  "surface": "#24283b",
  "fg": "#c0caf5",
  "muted": "#565f89",
  "accent": "#7aa2f7",
  "border": "#3b4261"
}
```

Add a new theme by dropping another `<name>.json` file into `colorschemes/`.

---

## Plugins

Search sources beyond apps plug in as directories under `src/plugins/<name>/`
(`plugin.json` manifest + `plugin.py` with `search()`/`activate()`). Drop a
directory in or out and reload — no other changes needed. The bundled
**Google Search** plugin (`src/plugins/google/`) is the reference example:
when no app matches it offers a Google search (Enter = default browser,
Alt+Enter = private window). The **Calculator** plugin (`src/plugins/calculator/`)
shows for arithmetic queries (`2+2`, `sqrt(16)`, or `=…`/`calc …`) and copies
the result to the clipboard (Alt+Enter copies the full expression). The
**Converter** plugin (`src/plugins/converter/`) handles units offline
(`100 km to miles`, `72f`) and currency with background-cached rates
(`1000000 IDR to USD`). The **YouTube** plugin (`src/plugins/youtube/`)
triggers on a `yt ` / `youtube ` prefix and opens the results page
(Alt+Enter = private window). The **Color** plugin (`src/plugins/color/`)
converts hex/rgb/hsl/hsv with alpha (`#ff003380`, `rgba(255,0,51,0.5)`)
and shows the color itself as a swatch in the search bar. The **Emoji**
picker (`src/plugins/emoji/`) triggers on `emoji <name>` or `:shortcode:`
and copies the emoji (Alt+Enter copies the shortcode). The **Clipboard**
plugin (`src/plugins/clipboard/`) searches cliphist history via `clip <words>`.
The
**Window** switcher (`src/plugins/window/`) focuses open windows on KDE via
`win <words>` (KWin's WindowsRunner over D-Bus). The **Audio Sink** plugin
(`src/plugins/audio/`) switches the default output with `/sink <words>`
(Ctrl+D mutes), and **Tmux** (`src/plugins/tmux/`) jumps between sessions
with `/tmux <words>` (Ctrl+D kills the selected one). Full specification and
per-plugin dependencies: [`docs/plugin.md`](docs/plugin.md).

## CLI Commands

| Command | Description |
| --- | --- |
| `neoscope daemon` | Starts the background Qt/QML daemon, `kdeglobals` watcher, and UNIX IPC socket. |
| `neoscope open [seed]` | Opens the overlay, optionally pre-seeding the search box with `seed`. |
| `neoscope toggle [seed]` | Toggles the overlay (this is what the global shortcut should bind to). |
| `neoscope hide` | Hides the overlay and clears any pending buffer. |
| `neoscope reload` | Reloads config and plugins in the running daemon (after editing `config.json` or adding/removing plugins). |
| `neoscope clear-cache` | Clears plugin caches (color swatches on disk, currency rates in memory) via each plugin's optional `clear_cache()` hook and prints a per-plugin size summary with total freed; works even with the daemon stopped for on-disk caches. |
| `neoscope buffer-key <key>` | Buffers a keystroke (`a-z`, `0-9`, space, `-`, `.`, `Backspace`, `Return`, `Escape`) and ensures the overlay is visible. |
| `neoscope flush` | Flushes the buffered text into the search line (and launches the top match if `Return` was buffered). |
| `neoscope list-colorschemes` | Lists available JSON colorschemes found in `colorschemes/`. |
| `neoscope set-colorscheme <name>` | Switches to a built-in colorscheme, sets `followSystem` to `false`, and reloads the running daemon. |
| `neoscope follow-system on\|off` | Toggles live syncing with `~/.config/kdeglobals` and reloads the running daemon. |

### Examples

```bash
# Inspect and switch colorschemes
neoscope list-colorschemes
neoscope set-colorscheme tokyonight
neoscope follow-system on

# Start daemon manually (for testing)
neoscope daemon &

# Open directly
neoscope open "fire"

# Test buffered keystroke flow
neoscope buffer-key f
neoscope buffer-key i
neoscope flush

# Apply config/plugin edits, or clear plugin caches (with size summary)
neoscope reload
neoscope clear-cache
```

---

## Overlay Keyboard Shortcuts

When the `neoscope` window is open:

- **`↑` / `↓`** (or `Ctrl+P` / `Ctrl+N`) — Move selection up/down
- **`Enter`** — Activate the selected result (launch the app, or run the plugin's primary action, e.g. copy the calculator result)
- **`Alt+Enter`** — Secondary action (e.g. Google/YouTube private window, copy the full expression)
- **`Ctrl+H` / `Ctrl+L`** — Cycle built-in colorschemes (automatically turns `followSystem` off)
- **`Ctrl+[`** / **`Esc`** — Close the overlay
- **`Ctrl+D`** — Plugin-defined keybinding, e.g. delete the selected clipboard entry (only active on results from plugins that declare it)
- **Mouse** — Hovering selects a row; clicking activates it

The leading search-bar icon mirrors the selected result: a plugin's own icon (e.g. the Google logo, a live color swatch, the emoji face) replaces the default `⌕` glyph while one of its results is selected.

---

## Autostart & Shortcuts (KDE Plasma 6)

### 1. Autostart the Daemon

The dotfiles installer does this for you: `manifest.jsonc` copies
`src/neoscope.service` to `~/.config/systemd/user/` and
`builds/install.sh` masks KRunner and enables the service. Manually, it is just:

```bash
mkdir -p ~/.config/systemd/user
cp src/neoscope.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now neoscope.service
```

### 2. Bind a Global Shortcut

Open **System Settings → Keyboard → Shortcuts → Command or Script** and bind your preferred key (e.g., `Alt+Space`) to:

```bash
neoscope toggle
```

### 3. (Optional) Disable KRunner

If you are replacing KRunner completely on Nobara KDE:

1. In **System Settings → Keyboard → Shortcuts → KRunner**, uncheck/clear its default shortcuts (`Alt+Space`, `Alt+F2`, `Search`).
2. Stop and mask the user service:

   ```bash
   systemctl --user stop plasma-krunner.service
   systemctl --user mask plasma-krunner.service
   ```

To restore KRunner later:

```bash
systemctl --user unmask plasma-krunner.service
systemctl --user start plasma-krunner.service
```

---

To restart the Daemon:

```bash
systemctl --user restart neoscope.service
```

## Troubleshooting

- **`ModuleNotFoundError: No module named 'PyQt6'`**  
  Install `python3-pyqt6` with `sudo dnf install python3-pyqt6`, and verify `neoscope` uses `/usr/bin/python3` rather than a virtualenv without PyQt6.
- **`neoscope open` shows nothing**  
  Run `neoscope daemon` in the foreground (without `&`) to check for QML warnings or path errors, and verify the socket exists under `$XDG_RUNTIME_DIR`.
- **Renaming mismatches**  
  If you renamed files, sockets, or folders, double-check `SOCK_PATH` / `BUFFER_PATH` / `BASE_DIR` in `backend/paths.py` and the QML load path in `backend/daemon.py` (`run_daemon`).
- **A plugin shows nothing**  
  Check `journalctl --user -u neoscope.service` for `Skipping plugin …`; see [`docs/plugin.md` §11](docs/plugin.md#11-troubleshooting) for per-plugin triggers and common causes.
- **`Mb` vs `MB`**  
  Data units are case-sensitive by design: `MB` = megabyte, `Mb` = megabit (8×).
