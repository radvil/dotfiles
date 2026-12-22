# neo-search

An **Omarchy-inspired instant search launcher** for **KDE Plasma 6** (Nobara / Fedora).  
It runs as a lightweight Python + PyQt6/QML daemon with a UNIX socket IPC layer, live KDE `kdeglobals` color-scheme syncing, built-in JSON colorschemes, and a buffered keystroke flow inspired by `omarchy-instant-search`.

---

## Features

- **Instant app launcher** indexing `.desktop` files across standard XDG application directories.
- **System colorscheme tracking** by default (`followSystem: true`), watching `~/.config/kdeglobals` for live Plasma theme changes.
- **Built-in colorschemes** stored as editable JSON files (`tokyonight`, `catppuccin`, `gruvbox`, `nord`, `rosepine`, `hackerman`).
- **CLI colorscheme & IPC control** (`set-colorscheme`, `follow-system`, `open`, `hide`, `buffer-key`, `flush`).
- **Race-free keystroke buffering** while the overlay opens, with a configurable safety timeout (`bufferTimeoutMs`).
- **Dotfiles-friendly** path resolution (automatically follows symlinks, with optional `NEO_SEARCH_DIR` override).

---

## Dependencies (Nobara / Fedora)

Install the system PyQt6 bindings matching Fedora/Nobara's Qt6/Plasma 6 stack:

```bash
sudo dnf install python3-pyqt6        # Nobara / Fedora
sudo pacman -S python-pyqt6           # Arch / CachyOS
```

Verify the import:

```bash
python3 -c "from PyQt6.QtCore import QObject; print('PyQt6 OK')"
```

---

## Directory Layout

Everything lives in this dotfiles component (`neo-search/`):

```text
neo-search/src/
├── neo-search                  # Executable CLI + daemon + IPC controller
├── config.json                 # Main configuration
├── colorschemes/
│   ├── tokyonight.json
│   ├── catppuccin.json
│   ├── gruvbox.json
│   ├── nord.json
│   ├── rosepine.json
│   └── hackerman.json
└── ui/
    └── Main.qml                # Frameless QML overlay
```

Runtime files are kept out of your dotfiles directory under `$XDG_RUNTIME_DIR`:

- Socket: `$XDG_RUNTIME_DIR/neo-search.sock` *(or your renamed socket path in `neo-search`)*
- Buffer file: `$XDG_RUNTIME_DIR/instant-search-buffer`

---

## Installation & Symlinking

1. Make the script executable and symlink it into `~/.local/bin`:

   ```bash
   chmod +x "$DOTFILES/src/neo-search"
   mkdir -p ~/.local/bin
   ln -sf "$DOTFILES/src/neo-search" ~/.local/bin/neo-search
   ```

2. `neo-search` resolves its base directory automatically using:

   ```python
   SCRIPT_PATH = Path(__file__).resolve()
   BASE_DIR = Path(os.environ.get("NEO_SEARCH_DIR", SCRIPT_PATH.parent))
   ```

   You **do not** need to set `NEO_SEARCH_DIR`. It only acts as an optional override if you ever want to load `config.json` and `colorschemes/` from a different folder.

---

## Configuration

### `config.json`

```json
{
  "followSystem": true,
  "activeColorscheme": "tokyonight",
  "bufferTimeoutMs": 2000,
  "maxResults": 12,
  "searchPosition": "center"
}
```

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `followSystem` | boolean | `true` | When `true`, follows KDE's active colors in `~/.config/kdeglobals`. When `false`, uses `activeColorscheme`. |
| `activeColorscheme` | string | `"tokyonight"` | Filename stem (without `.json`) of the active palette inside `colorschemes/`. |
| `bufferTimeoutMs` | integer | `2000` | Safety timeout (ms) before buffered keystrokes are automatically flushed. |
| `maxResults` | integer | `12` | Maximum number of app results shown in the launcher list. |
| `searchPosition` | string | `"center"` | Search-bar anchor: `"top"`, `"center"`, or `"bottom"`. The window geometry is fixed (full-height, pinned), so the bar never moves while searching. Results grow downward from the bar, except at `"bottom"` (and when they'd overflow at `"center"` on short screens) where they grow upward above it. Apply changes with `neo-search reload`. |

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
plugin (`src/plugins/clipboard/`) searches cliphist history via `clip <words>`
(optional dependency: needs `cliphist` running; dormant without it). The
**Window** switcher (`src/plugins/window/`) focuses open windows on KDE via
`win <words>` (KWin's WindowsRunner over D-Bus). Full specification: [`docs/plugin.md`](docs/plugin.md).

## CLI Commands

| Command | Description |
| --- | --- |
| `neo-search daemon` | Starts the background Qt/QML daemon, `kdeglobals` watcher, and UNIX IPC socket. |
| `neo-search open [seed]` | Opens the overlay, optionally pre-seeding the search box with `seed`. |
| `neo-search toggle [seed]` | Toggles the overlay (this is what the global shortcut should bind to). |
| `neo-search hide` | Hides the overlay and clears any pending buffer. |
| `neo-search reload` | Reloads config and plugins in the running daemon (after editing `config.json` or adding/removing plugins). |
| `neo-search clear-cache` | Clears plugin caches (color swatches on disk, currency rates in memory) via each plugin's optional `clear_cache()` hook and prints a per-plugin size summary with total freed; works even with the daemon stopped for on-disk caches. |
| `neo-search buffer-key <key>` | Buffers a keystroke (`a-z`, `0-9`, space, `-`, `.`, `Backspace`, `Return`, `Escape`) and ensures the overlay is visible. |
| `neo-search flush` | Flushes the buffered text into the search line (and launches the top match if `Return` was buffered). |
| `neo-search list-colorschemes` | Lists available JSON colorschemes found in `colorschemes/`. |
| `neo-search set-colorscheme <name>` | Switches to a built-in colorscheme, sets `followSystem` to `false`, and reloads the running daemon. |
| `neo-search follow-system on\|off` | Toggles live syncing with `~/.config/kdeglobals` and reloads the running daemon. |

### Examples

```bash
# Inspect and switch colorschemes
neo-search list-colorschemes
neo-search set-colorscheme tokyonight
neo-search follow-system on

# Start daemon manually (for testing)
neo-search daemon &

# Open directly
neo-search open "fire"

# Test buffered keystroke flow
neo-search buffer-key f
neo-search buffer-key i
neo-search flush
```

---

## Overlay Keyboard Shortcuts

When the `neo-search` window is open:

- **`↑` / `↓`** — Move selection up/down
- **`Ctrl+H` / `Ctrl+L`** — Cycle built-in colorschemes (automatically turns `followSystem` off)
- **`Enter`** — Launch the selected application
- **`Esc`** — Close the overlay
- **System / Theme button** — Click to toggle between `followSystem` and the active built-in colorscheme

---

## Autostart & Shortcuts (KDE Plasma 6)

### 1. Autostart the Daemon

The dotfiles installer does this for you: `manifest.jsonc` copies
`src/neo-search.service` to `~/.config/systemd/user/` and
`builds/install.sh` masks KRunner and enables the service. Manually, it is just:

```bash
mkdir -p ~/.config/systemd/user
cp src/neo-search.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now neo-search.service
```

### 2. Bind a Global Shortcut

Open **System Settings → Keyboard → Shortcuts → Command or Script** and bind your preferred key (e.g., `Alt+Space`) to:

```bash
neo-search toggle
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
systemctl --user restart neo-search.service
```

## Troubleshooting

- **`ModuleNotFoundError: No module named 'PyQt6'`**  
  Install `python3-pyqt6` with `sudo dnf install python3-pyqt6`, and verify `neo-search` uses `/usr/bin/python3` rather than a virtualenv without PyQt6.
- **`neo-search open` shows nothing**  
  Run `neo-search daemon` in the foreground (without `&`) to check for QML warnings or path errors, and verify the socket exists under `$XDG_RUNTIME_DIR`.
- **Renaming mismatches**  
  If you renamed files, sockets, or folders, double-check `SOCK_PATH`, `BUFFER_PATH`, and `engine.load(BASE_DIR / "ui/Main.qml")` inside `neo-search`.
