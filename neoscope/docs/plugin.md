# neoscope plugin specification

How search *sources* plug into neoscope: `.desktop` app indexing is
built in; everything else (web search, file search, calculations, …)
is a **plugin**. This document is the complete contract: requirements,
the manifest format, the Python API, result/activation semantics, and
the reference plugin (Google Search).

---

## 1. Requirements

### Functional

| # | Requirement |
|---|---|
| R1 | Plugins are discovered at daemon start (and on `reload_config`) from `src/plugins/<id>/` directories — no registry edits, no restart of the machine. |
| R2 | A plugin is plugged in/out by adding/removing its directory. Removing the directory fully removes the plugin on next reload. |
| R3 | Each plugin declares metadata in `plugin.json` (id, name, version, api level, icon, visibility, options). The directory contains `plugin.py` plus optional assets (e.g. an icon). |
| R4 | Plugins contribute results to the same list as apps, after app results. The user selects with ↑/↓ and activates with Enter (primary) or Alt+Enter (secondary). |
| R5 | A plugin can opt into “only when nothing else matched” visibility (`showWhen: "no_results"`) or always-visible results (`"always"`), per plugin, in its manifest. |
| R6 | Plugins can be enabled/disabled without code changes: manifest `enabled` as the shipped default, overridden per-user in `config.json` under `plugins.<id>.enabled`. |
| R7 | Activation is dispatched by result kind: apps launch their `Exec`; plugin results call the owning plugin’s `activate()` with the result payload and a primary/secondary flag. |
| R8 | Results carry an icon. Resolution order: result icon → plugin manifest icon → theme fallback (`application-x-executable`, `image-missing`). Relative icon filenames resolve inside the plugin directory (shipped assets such as `google.svg`). |

### Non-functional / safety

| # | Requirement |
|---|---|
| R9 | **Isolation:** a plugin that fails to import, has a bad manifest, throws in `search()`/`activate()`, or returns malformed results is skipped/logged — it must never crash the daemon or block other results. |
| R10 | **No shell:** activation must use argv arrays (`subprocess.Popen([...])`), never string-formatted shell commands. Queries are data, never code. |
| R11 | **Non-blocking:** `search()` runs on the UI query path (return promptly, no network waits); `activate()` runs on a daemon thread — it may launch processes but must not block the overlay. |
| R12 | **Validation:** the daemon validates every plugin result (title required, types coerced, payload must be a JSON-shaped dict) before it reaches QML. |
| R13 | **Logging:** plugin lifecycle problems go through `logging` (`neoscope.plugin.*`), never `print` to stdout. |

---

## 2. Architecture

```
~/.local/bin/neoscope ──symlink──▶ src/neoscope   (thin index: sys.path + cli.main)
                                        │
                              src/backend/ (package)
              ┌─────────────────────────┼──────────────────────────┐
              │ plugins.load_plugins()  │ apps.load_desktop_apps() │
              ▼                         ▼                          ▼
        src/plugins/*/            /usr/share/applications   ui/Main.qml
        plugin.json+plugin.py     ~/.local/share/...        ui/components/
              │                         │                          ▲
              └──────────┬──────────────┘                          │
                         ▼                                         │
              Backend.search(query) ──▶ unified result list ───────┘
                         │            (apps first, plugins after)
              Backend.launchResult(result, secondary)   Backend.keybindingAction()
                    │                       │                    │
              kind == "app"            kind == "plugin"     plugin.handle_action()
                    │                       │             (synchronous, overlay stays)
              Popen(exec argv)       plugin.activate(payload, ctx, secondary)
                                            │ (daemon thread)
                                    e.g. Google: Popen([browser, url])
```

Key points:

- Discovery/validation/normalization live **outside** the Qt classes
  (`backend/plugins.py`), so they are testable (and usable) without
  PyQt6 — consistent with the lazy-Qt CLI design.
- `Backend.search()` merges; `Backend.launchResult(result, secondary)`
  is the single activation entry point used by Enter, Alt+Enter,
  mouse click, and the buffered-keystroke `Return` submit path.
- Plugin code is loaded with `importlib` from its file path under a
  private module name (`neoscope_plugin_<id>`). Plugins are trusted
  local code (same repo), but are still crash-isolated per R9.

---

## 3. Directory layout

```
src/plugins/               <- bundled plugins (shipped with neoscope)
  google/                  <- one directory per plugin; dir name == manifest "id"
    plugin.json            <- manifest (required)
    plugin.py              <- plugin code (required)
    google.svg             <- optional assets, referenced relatively
  <another-plugin>/
    plugin.json
    plugin.py

~/.config/neoscope/plugins/  <- user plugins (merged; user overrides bundled on same id)
  <plugin-id>/
    plugin.json
    plugin.py
```

Plug in: create the directory (bundled or `~/.config/neoscope/plugins/`) →
`neoscope reload` (or restart the daemon) → plugin is live. Plug out:
delete the directory → reload → plugin is gone. No other file needs editing.
Enable/disable without deleting: `"enabled": false` in the plugin's config
section (see §4).

`~/.config/neoscope/plugins/` is the user plugin dir. It is merged with bundled
plugins; if the same plugin id exists in both, the user plugin wins.

---

## 4. Manifest (`plugin.json`)

| Field | Type | Required | Default | Meaning |
|---|---|---|---|---|
| `id` | string | yes | — | Must equal the directory name (`[a-z0-9_-]+` recommended). Used for config overrides and result routing. |
| `name` | string | yes | — | Human-readable name (logging/docs). |
| `version` | string | no | `"0.0.0"` | Plugin's own version, informational. |
| `api` | integer | no | `1` | Plugin API level. Supported: `1` and `2` (v1 fully compatible). New plugins should use `2`. Unsupported values are skipped with a warning. |
| `enabled` | boolean | no | `true` | Shipped default. Overridden by `config.json` `plugins.<id>.enabled`. |
| `description` | string | no | `""` | One-line summary, shown in docs/diagnostics. |
| `icon` | string | no | `""` | Default icon for this plugin's results: a theme icon name, an absolute path, or a path relative to the plugin directory (e.g. `"google.svg"`). |
| `searchBarIcon` | string | no | `""` | Icon shown in the **search bar** while one of this plugin's results is selected/hovered (see §7a). Same forms as `icon`. Empty = keep the default search glyph. |
| `showWhen` | `"always"` \| `"no_results"` | no | `"always"` | `"always"`: results appended after app results. `"no_results"`: results only included when zero app results matched. |
| `keybindings` | object | no | `{}` | Action name → key combo (e.g. `"delete": "Ctrl+D"`), active **only** while one of this plugin's results is selected (§7b). |
| `options` | object | no | `{}` | Plugin-specific settings, passed to `search()`/`activate()` as `ctx["options"]`. |

Example:

```json
{
  "id": "google",
  "name": "Google Search",
  "version": "1.0.0",
  "api": 1,
  "enabled": true,
  "description": "Search Google in the default browser.",
  "icon": "google.svg",
  "showWhen": "no_results",
  "options": { "url": "https://www.google.com/search?q={query}" }
}
```

### User overrides (`src/config.json`)

```json
"plugins": {
  "google": { "enabled": false }
}
```

`enabled` here wins over the manifest. The whole `plugins` section is
optional. Invalid shapes are coerced to `{}` by config validation.

**Why two `enabled` switches?** They have different owners:

- The **manifest** `enabled` is the plugin author's *shipped
  default* — it travels with the plugin code. A plugin you copy in
  from elsewhere starts in whatever state its author chose (most
  ship `true`; e.g. a network-dependent or experimental plugin
  might ship `false` = opt-in).
- The **config** `plugins.<id>.enabled` is the *user's* override for
  this instance. Precedence is
  `config.plugins[id].enabled ?? manifest.enabled ?? true`
  (see `load_plugins()`).

Consequences worth relying on:

- Plug a plugin out temporarily without touching its files: set
  `"enabled": false` in `config.json`, run `neoscope reload`.
- Updating/replacing a plugin directory never silently re-enables
  a plugin you disabled (or disables one you enabled) — your
  choice lives in your config, not in their code.
- Enable a shipped-disabled plugin the same way, without editing
  its manifest (which a plugin update would overwrite).

---

## 5. Python API (`plugin.py`)

### v1 (legacy, still supported)

A v1 plugin module **must** define two callables; modules missing either
are skipped at load time (unless it is a capability-only plugin, see v2).

### `search(query, ctx) -> list[dict]`

Called on every keystroke.

- `query: str` — the current query text, `strip()`ped but with its
  **original case preserved**. App matching lower-cases internally;
  plugins get the raw casing because it matters for some inputs
  (data units: `MB` megabyte vs `Mb` megabit). Lower-case yourself
  when matching case-insensitively.
- `ctx: dict` — `{"query": str, "options": dict, "config": dict}`
  (`config` = this plugin's `config.json` section, `{}` if absent).
- Returns a list of result dicts (schema in §6). Return `[]` for no
  results (including empty query). Must return promptly (R11) —
  synchronous network calls are not acceptable here.

### `activate(payload, ctx, secondary=False) -> None`

Called when the user activates one of this plugin's results.

- `payload: dict` — the exact dict this plugin returned for that
  result (round-tripped through QML; keep it JSON-shaped: str/int/
  bool/list/dict only).
- `ctx: dict` — `{"secondary": bool, "options": dict, "config": dict}`.
- `secondary: bool` — `False` for Enter/click, `True` for Alt+Enter.
  Plugins decide what secondary means (e.g. private browsing);
  plugins without a secondary meaning should treat it as primary.
- Runs on a daemon thread (the daemon wraps the call). Still: launch
  processes and return; do not block. Exceptions are caught and
  logged by the daemon — but prefer handling expected errors locally
  with a warning log.

### `handle_action(action, payload, ctx) -> bool` (optional)

Called when the user presses a key bound in this plugin's manifest
`keybindings` (§7b) while one of its results is selected. Unlike
`activate()` this runs **synchronously** (QML refreshes results
immediately after, if you return `True`) — keep it fast/local.
Return `True` if handled: the overlay stays open and results are
re-queried with the selection index preserved (clamped). Return
`False` to fall through to normal key handling. Invalidate any
list caches you own inside the hook so the refresh sees fresh data.

### `clear_cache() -> int | None` (optional)

Called by `neoscope clear-cache` (daemon IPC `clear_cache`) for
every loaded plugin defining it. Use it to drop caches you own:
files under `$XDG_RUNTIME_DIR`, in-memory tables, etc. Must be
fast, idempotent, and safe when caches are already empty; spawn a
thread if a refetch is needed (Converter does exactly this for
currency rates). Plugins without the hook are skipped; the CLI
also sweeps the color-swatch directory directly so clearing works
while the daemon is down (in-memory caches die with the daemon
anyway). Return an `int` (bytes freed, e.g. on-disk file sizes or
the serialized size of an in-memory table) and the CLI aggregates
it into a per-plugin + total summary:
`Cleared caches: color (1.2 KiB), converter (4.1 KiB) — total 5.3 KiB freed`.

### Minimal example

```python
# src/plugins/calculator/plugin.py
import math

def search(query, ctx):
    try:
        value = eval(query, {"__builtins__": {}}, {"sqrt": math.sqrt})  # demo only!
    except Exception:
        return []
    return [{
        "title": f"= {value}",
        "subtitle": "Calculator · Enter: copy result",
        "payload": {"value": str(value)},
    }]

def activate(payload, ctx, secondary=False):
    ...  # e.g. copy payload["value"] to the clipboard
```

(Never ship the `eval` above in a real plugin — parse/validate input
yourself; see §8.)

---


### v2 extensions (api 1 compatible, api 2 recommended)

v2 keeps v1 behavior intact. Existing v1 plugins (`search` + `activate`) work unchanged.

#### `setup(api)` (optional)

Called once when the plugin is loaded (before UI wiring during runtime resolve).

```python
def setup(api):
    api.register_theme("mytheme", {...})
```

`api` is a `PluginAPI` instance (public, stable surface):

- `api.plugin_id`, `api.manifest`, `api.plugin_dir`, `api.options` (merged plugin config section)
- `api.logger`
- Themes: `register_theme(name, palette, *, builtin=False, on_activate=None)`, `unregister_themes()`, `list_themes()`, `get_theme(name)`, `apply_theme(name)`, `apply_follow_system()`
- Search providers: `register_search_provider(provider)`
- Contributions: `register_command(...)`, `register_keybinding(...)`, `register_action(...)`, `register_layout_hints({...})`

#### Layout hints (`register_layout_hints`)

Plugins may suggest layout values; the daemon validates them and merges them
at resolve time. **User config wins over hints**, and hints win over built-in
defaults. Unknown keys or invalid values are ignored (warning logged).

Supported keys:

| Key | Type | Meaning |
| --- | --- | --- |
| `searchPosition` | `"top"` \| `"center"` \| `"bottom"` | Search bar anchor position |
| `maxVisibleRows` | integer `1..20` | Maximum visible result rows before scrolling |

#### QML UI slots (`api.register_ui_slot`, api 3)

Plugins (trusted local code, like all plugins) may contribute a QML
component for a core UI slot. See `docs/qml-slot-adr.md` for the full
decision record. Currently supported slots: `detail` (panel for the
selected result, below/above the results list), `searchbar`
(display-only component overlaid on the search pill for the selected
result; while loaded it takes visual precedence over the declarative
`ui.searchBar` decoration, which remains the fallback on error/absent),
and `row` (small display-only component inside a result row; bounded to
visible delegates, loaded async, only for plugins that registered it).

**Minimal end-to-end example** (see `src/plugins/qmlslot-demo/`, disabled by
default; enable it then type `/slotdemo`):

`plugin.json` (api 3): `{"id":"qmlslot-demo","api":3,"enabled":false,...}`

```python
# plugin.py
def setup(api):
    api.register_ui_slot("detail", "detail.qml")
    api.register_ui_slot("searchbar", "searchbar.qml")

def search(query, ctx):
    if not (query or "").lower().startswith("/slotdemo"):
        return []
    text = (query or "")[len("/slotdemo"):].strip() or "hello from qml slot"
    return [{"title": "QML slot demo", "subtitle": text, "payload": {"text": text}}]
```

```qml
// detail.qml (searchbar.qml is the same shape; root Item/Rectangle, anchors.fill for searchbar)
import QtQuick
Rectangle {
    property var result: ({})    // read-only context injected by core
    property var payload: ({})
    property var themePal: ({})
    property real uiScale: 1
    // render using payload/themePal/uiScale; keep display-only (no backend access)
}
```

- The component file must live inside the plugin directory; unknown
  slots, missing files, and registrations from `api < 3` plugins are
  dropped with a warning at resolve time.
- Loaded component receives read-only context properties: `result`
  (normalized result), `payload`, `themePal` (palette map), `uiScale`.
  The `backend` object is **not** exposed. Display-only in v1: actions
  stay on Enter/Alt+Enter/keybindings.
- Any load/bind error hides the slot (fallback: no panel / declarative
  decoration) and logs a warning with plugin+slot; the daemon and other
  results are unaffected. `reload_config` re-resolves and rebinds, so QML
  edits apply without a daemon restart.
- Diagnostics: `neoscope plugins` reports registered slot names per plugin
  (`ui_slots=detail,searchbar`); missing/broken slot files log
  `Plugin <id> <slot> slot ... (ignored)`.

`on_activate` (theme hook) is called after a theme is applied via `api.apply_theme()` (and CLI set-colorscheme). Hooks should be fast and detached; exceptions are logged.

#### Declarative `THEMES` (optional)

```python
THEMES = {
    "mytheme": {"name": "mytheme", "bg": "#111", "surface": "#222", "fg": "#eee", "muted": "#888", "accent": "#7aa2f7", "border": "#444"}
}
```

#### Capability-only plugins

A plugin may omit `search/activate` if it contributes via `setup(api)` and/or `THEMES` (e.g. theme-only plugin). The loader will provide no-op search/activate.

#### Search providers (explicit, optional)

v1 auto-adapts module `search/activate` into a provider. v2 may register providers explicitly:

```python
api.register_search_provider({
    "id": "my-provider",        # optional, defaults to plugin id
    "search": search,            # required
    "activate": activate,        # required
    "handle_action": handle_action,  # optional
    "preview": preview,          # optional: (payload, ctx) -> dict
    "showWhen": "always",       # optional
})
```

#### Plugin config/options

User config:

```json
"plugins": {
  "theme-arlecchino": {
    "enabled": true,
    "nvimReloadCommand": "LoviReload {variant}"
  }
}
```

Merged section is exposed as `api.options` and passed as `ctx["config"]`/`ctx["options"]` to provider functions.

## 6. Result schema

Plugins return dicts; the daemon normalizes/validates them
(`_normalize_plugin_result`) before QML ever sees them:

| Field | Type | Required | Meaning |
|---|---|---|---|
| `title` | string | **yes** | Primary line. Missing/blank → result dropped. |
| `subtitle` | string | no | Secondary line (default `""`). Apps use their `Exec` here. |
| `icon` | string | no | Theme icon name, absolute path, or plugin-relative asset path (resolved to absolute by the daemon). Falls back to manifest `icon`, then the generic theme fallback. |
| `searchBarIcon` | string | no | Per-result override of the manifest's `searchBarIcon` for the search-bar swap (§7a). Same resolution rules as `icon`. |
| `payload` | object | no | Opaque JSON-shaped data handed back to `activate()` (default `{}`). |
| `badge` | string | no | Small status badge shown on the result row (e.g. `active`, `default`, `muted`). |
| `badges` | list[string] | no | Multiple badges (first is also exposed as `badge`). |
| `preview` | object | no | Declarative preview payload (`title/body/lines/kv/image/format`). Can also be provided via provider `preview()` hook. |
| `ui` | object | no | Declarative UI hints, **validated** by the daemon: unknown keys and invalid values are dropped (one deduped warning per plugin+key, logged as `result ui: … (dropped)`) and never reach QML; if nothing survives, `ui` is omitted. Canonical shape: `{"searchBar": {"border": "solid"\|"none", "borderColor": "#RRGGBB" or "#AARRGGBB", "borderWidth": 0–8}, "row": {"badgeTone": "<token>", "accent": "<hex>"}}`. (Legacy `border: "rainbow"` is still accepted by the schema but not rendered as a core preset; use a `searchbar` QML slot for animated/custom frames.) Legacy top-level `{"border": "<style>"}` is a deprecated alias for `searchBar.border`. Omit `ui` to keep defaults. |

Daemon-added fields (plugins must not set these):

| Field | Meaning |
|---|---|
| `kind` | `"app"` or `"plugin"` |
| `plugin` | Owning plugin id (`""` for apps) |

### Ordering & merging (daemon rules)

1. App results first, in the existing relevance order
   (prefix > substring-in-name > substring-in-exec), capped at
   `maxResults`.
2. Then plugin results: `always` plugins first (discovery order =
   directory name), then `no_results` fallbacks (discovery order),
   each plugin's results in the order it returned them. Running
   fallbacks last means an explicit-prefix result suppresses them
   (e.g. `yt …` hides the Google fallback).
3. `showWhen: "no_results"` plugins are skipped when any earlier
   result already exists (app or an earlier plugin's, in discovery
   order) — e.g. a matching Calculator result suppresses the Google
   fallback for `2+2`. With nothing matched they appear as the only
   results — the Spotlight-style web fallback.
4. Empty query → no results at all (apps or plugins).

---

## 7. Activation semantics

| Input | Target | Dispatch |
|---|---|---|
| Enter / click | app result | launch `payload.exec` (argv, no shell) |
| Enter / click | plugin result | `activate(payload, ctx, secondary=False)` |
| **Alt+Enter** | app result | same as Enter (apps ignore secondary) |
| **Alt+Enter** | plugin result | `activate(payload, ctx, secondary=True)` |
| Buffered `Return` keystroke (type-ahead flow) | first result | same as Enter on result[0] |

The overlay hides after any activation, as before.

### 7a. Search-bar icon hijack

The leading icon in the search bar reflects the **selected** result
(keyboard ↑/↓ or mouse hover — both drive `selectedIndex`):

| Selected result | Search-bar icon |
|---|---|
| plugin with `searchBarIcon` (manifest or per-result) | that icon (cross-fades in) |
| app result, plugin without one, or no results | default `⌕` glyph |

This is declarative — plugins never touch QML. Declare it once in
the manifest (`"searchBarIcon": "google.svg"`) for all results, or
override per result from `search()`. Icon resolution/encoding is
identical to result icons (theme name, absolute path, or
plugin-relative asset; percent-decoded by the image provider).
If the chosen icon fails to load, the default glyph stays.

### 7b. Per-plugin keybindings

Beyond Enter/Alt+Enter, a plugin may bind extra keys — **only while
one of its own results is selected** (keyboard or hover). Declared
in the manifest, dispatched by the daemon, handled by the plugin:

```json
"keybindings": { "delete": "Ctrl+D" }
```

```python
def handle_action(action, payload, ctx) -> bool:
    if action == "delete":
        ...  # e.g. cliphist delete payload["id"]; invalidate caches
        return True
    return False
```

Semantics:

- Combo matching is case/space-insensitive (`Ctrl+D`); QML builds
  combos as `Ctrl+Alt+Shift+Meta+<key>` from modifiers + key name.
- App results and plugins without bindings: keys behave as before.
- Handled (`True`): overlay stays open, results are re-queried,
  selection index is preserved (clamped to the new list).
- Unhandled/exception: logged, key falls through, overlay unaffected.
- Advertise bindings in result subtitles so they're discoverable
  (Clipboard: `Ctrl+D: delete`).

---

## 8. Security & robustness rules for plugin authors

1. Never build shell strings from the query. Use argv arrays.
2. URL-encode user text (`urllib.parse.quote_plus`) before embedding
   in URLs.
3. Treat `payload` as untrusted on the way back in — re-validate
   types before use (the daemon guarantees dict shape, not content).
4. No network access in `search()`; if a future async API lands, it
   will be a new `api` level.
5. Catch your own expected errors and log them
   (`logger.warning(...)`); the daemon's catch-all is a safety net,
   not flow control.
6. Keep assets inside your plugin directory; reference them by
   relative path from the manifest/results.

---

## 9. Bundled plugins

Every plugin shipped in `src/plugins/` is documented below; the Google
one is the reference example to copy.

| Plugin | Trigger | Section |
|---|---|---|
| Google Search | fallback (no results) | §9 |
| Calculator | arithmetic / `=` / `calc` | [§9b](#9b-calculator) |
| Converter | `<n> <unit>`, currency codes | [§9c](#9c-converter) |
| YouTube | `/yt` / `/youtube` | [§9d](#9d-youtube-search) |
| Color | `#hex`, `rgb()`, `hsl()`, names | [§9e](#9e-color-converter) |
| Emoji | `emoji <words>`, `:code` | [§9f](#9f-emoji-picker) |
| Clipboard | `clip` / `cp` (cliphist) | [§9g](#9g-clipboard-history-cliphist) |
| Window | `/w` / `/win` (KWin) | [§9h](#9h-window-switcher-kwin) |
| Audio Sink | `/sink` / `/audio` (pactl/wpctl) | [§9i](#9i-audio-sink) |
| Tmux | `/tmux` / `/mx` | [§9j](#9j-tmux-sessions) |
| Command Line | `/cmd` | [§9k](#9k-command-line) |

### Plugin dependencies

Core dependencies (Python, PyQt6/Qt6 QML, systemd) live in the
component [README](../README.md#dependencies). Plugins add their own,
optional ones and stay **dormant** (no results, one warning at most)
when one is missing — a plugin dependency never breaks the daemon:

| Plugin | Extra dependency | Without it |
|---|---|---|
| Google, YouTube | default browser; `xdg-utils` (`xdg-open`/`xdg-settings`) | falls back to `xdg-open`; Alt+Enter (private) needs a recognisable browser |
| Calculator, Converter, Color, Emoji, Clipboard, Window | a clipboard tool for copy actions: `wl-clipboard` (Wayland) or `xclip`/`xsel` (X11) | results still show; activation logs “No clipboard tool found” |
| Converter (currency) | network access to `options.ratesUrl` | unit conversions keep working; currency results appear only once rates are cached |
| Clipboard | `cliphist` + its watcher service (`cliphist-paste.service`, uses `wl-paste`) | plugin dormant |
| Window | KDE Plasma/KWin on the session bus + `busctl` (systemd) | plugin dormant |
| Audio Sink | `pactl` (PipeWire/PulseAudio) or `wpctl` (wireplumber) | plugin dormant |
| Tmux | `tmux` (+ a terminal to attach: kitty/`$TERMINAL`/xdg-terminal-exec) | plugin dormant; switching still works inside tmux |
| Command Line | `systemctl` / `loginctl` (systemd/logind) for power/lock actions | those actions log a warning and no-op; plugin listing still works |
| Color, Emoji, Calculator | none beyond the clipboard tool | — |

Install hints: `sudo dnf install wl-clipboard cliphist xdg-utils` (Nobara/
Fedora) · `sudo pacman -S wl-clipboard cliphist xdg-utils` (Arch/CachyOS).

### Reference plugin: Google Search

`src/plugins/google/` — the example every plugin author should copy.

**Behaviour matrix**

| Query state | Result list | Enter | Alt+Enter |
|---|---|---|---|
| Apps match | apps only (`showWhen: "no_results"`) | launch app | launch app |
| No app matches | single “Search Google for "…"” result with the Google icon | open `https://www.google.com/search?q=<query>` in default browser | same URL, private/incognito window |

Set `"showWhen": "always"` in its manifest to instead always append
the Google result after app results.

**Details**

- Title: `Search Google for "<query>"`; subtitle advertises both
  modes; icon: shipped `google.svg` (segmented-ring “G”), resolved
  relative to the plugin directory. (QML percent-encodes icon ids, so
  the image provider percent-decodes before resolving — absolute
  asset paths arrive as `%2F…` and are decoded back.)
- Query is `quote_plus`-encoded. URL template configurable via
  manifest `options.url` (`{query}` placeholder) — swap in another
  engine (e.g. DuckDuckGo) without code changes.
- Empty/whitespace query → no result.

**Default-browser detection** (in order):

1. `$BROWSER` (first shell-words; `%`-field tokens stripped).
2. `xdg-settings get default-web-browser` → `.desktop` file under the
   XDG application dirs → its `Exec` argv (`%u/%U/%f/%F` tokens
   stripped, URL appended as the final argument).
3. `xdg-open <url>`.

**Private flag mapping** (by executable basename):

| Browser | Flag |
|---|---|
| Firefox, LibreWolf, Zen, Waterfox | `-private` |
| Chromium, Google Chrome, Brave, Vivaldi, Edge | `--incognito` |
| anything else | unsupported → log a warning, open normally |

---

### 9b. Calculator

`src/plugins/calculator/` — also documents the recommended trigger
pattern for “suggest only when relevant” plugins:

| Query | Shows? | Why |
|---|---|---|
| `2+2`, `sqrt(16)`, `2^10`, `10%3`, `pi*2` | yes | Implicit trigger: valid arithmetic **and** an operator/function is present |
| `=42`, `calc 3*3` | yes | Explicit trigger: `=` or `calc ` prefix (even a bare number) |
| `42`, `hello`, `firefox` | no | No operator/function and no prefix — zero false positives |
| `1/0`, `2+`, `os.system(1)` | no | Fails safe evaluation → silently no result |

- `showWhen: "always"`: an explicit/valid math query signals intent
  even if an app happens to substring-match, and in practice maths
  queries rarely match app names, so it normally ends up sole/first.
- Evaluation uses a whitelist AST walker (operators incl. `^` as
  power, `sqrt/sin/…/log/ln/log10/abs/round/min/max`, constants
  `pi/tau/e`; size/exponent/result guards) — never `eval()`.
  `%` is modulo; `log` is natural log.
- Activation copies to the clipboard (Wayland `wl-copy`, else
  `xclip`/`xsel`): Enter copies just the result (`4`), Alt+Enter
  copies expression + result (`sqrt(16) = 4`).
- Icon: shipped `calculator.svg`, resolved like Google's.

The general lesson for trigger design: implicit detection needs a
*structural* signal (operator/function/syntax that normal queries
don't have), plus an explicit escape-hatch prefix for edge cases —
never trigger on plain words/numbers alone.

### 9c. Converter

`src/plugins/converter/` — one plugin, two internal categories
sharing parser/result/clipboard logic:

| Query | Result |
|---|---|
| `100 km to miles`, `5 kg`, `72f`, `90 min` | unit conversion (static tables, **offline**) |
| `1000000 IDR to USD`, `USD 50 to IDR`, `$50 to IDR`, `50rb IDR` | currency conversion (cached rates) |

- **Trigger**: `<number> <unit> [to|in <unit>]` for units; amount +
  ISO code/symbol (`$ € £ ¥`, `Rp`) for currency. Amounts accept
  US (`1,000.50`) and Indonesian (`1.000.000`, `1.000,50`) formats,
  plus `rb`/`ribu` (×10³) and `jt`/`juta` (×10⁶) suffixes.
- **No target**: sensible default partner per unit (`km→mi`,
  `kg→lb`, `f→°C`…); currency defaults to `options.defaultCurrency`
  (USD), or IDR when the source is USD. **No amount**: an explicit
  bare pair defaults to 1 — `USD to IDR` (rates) and `feet to meters`
  (units; both sides must be known units, so false positives are
  negligible). Money values < 1 render in decimal, not exponent
  form (`1 IDR = 0.0000625 USD`).
- **Categories**: length, mass, volume, data (decimal SI), time —
  factor tables to a base unit; temperature is affine (offset math).
  Cross-category targets (`100 km to kg`) yield no result. Data is
  case-sensitive where it matters: exact-case `Kb/Mb/Gb/Tb` are
  *bits* (`1 GB = 8000 Mb`), every other casing is bytes
  (`1 GB = 1000 MB`). The daemon passes plugins the original-case
  query for this; app matching stays case-insensitive.
- **Currency needs the network, but search never waits for it**:
  rates are fetched on a background thread (ExchangeRate-API open
  endpoint by default, configurable via `options.ratesUrl`),
  cached in memory, refreshed hourly. `search()` reads only the
  cache: no cache yet → currency results suppressed, units keep
  working; stale cache (>1 day) → result labelled
  `rates cached Nd ago`. Disable entirely with
  `"options": {"currency": false}` (or the config override) for
  fully-offline operation.
- **Activation**: Enter copies `<value> <unit>`, Alt+Enter copies
  the full equation — same clipboard pattern as Calculator.

### 9d. YouTube Search

`src/plugins/youtube/` — prefix-triggered web search, modelled on
Google but with an explicit intent signal:

| Query | Result |
|---|---|
| `/yt lofi beats`, `/youtube lofi beats`, `/yt: lofi` | “Search YouTube for "lofi beats"” |
| `lofi beats` (no prefix) | nothing — never clutters, never competes with the Google fallback |

- Prefix (`/yt`, `/youtube`, optional `:`) is stripped; legacy `yt`/`youtube` still accepted. The rest is
  `quote_plus`-encoded into `options.url`
  (`https://www.youtube.com/results?search_query={query}`).
- Enter opens the results page in the default browser; Alt+Enter
  opens it in a private window (same auto-detection and flag mapping
  as Google, §9). Because the plugin is `showWhen: "always"` and
  fallbacks evaluate last (§6), a prefixed query suppresses the
  Google fallback instead of stacking under it.
- Icon: shipped `youtube.svg` (play button), also declared as
  `searchBarIcon`.
- Deliberately v1: Alt+Enter does **not** open the first video —
  that would require fetching/parsing the results page per query
  (slow, fragile), against the instant-search model.

### 9e. Color Converter

`src/plugins/color/` — pure computation, alpha-aware:

- **Accepted**: `#rgb`/`#rgba`/`#rrggbb`/`#rrggbbaa`, `rgb()`/`rgba()`
  (0–255 or % channels), `hsl()`/`hsla()`, `hsv()`/`hsb()`, and a
  small named-color table (incl. `transparent`). Alpha as 0–1 float,
  %, or hex byte. Out-of-range channels clamp (browser-style).
- **Results**: one row per format (HEX, RGB, HSL, HSV); alpha < 1
  renders the `a`-forms (`#RRGGBBAA`, `rgba()`, `hsla()`). Enter
  copies the selected format, Alt+Enter copies all four lines.
- **Swatch icon**: each result's `icon` *and* `searchBarIcon` is a
  generated swatch SVG of the exact color (checkerboard under
  transparency), cached per RGBA value under
  `$XDG_RUNTIME_DIR/neoscope-color-swatches/`; the shipped
  `palette.svg` is the fallback if writing fails.

### 9f. Emoji Picker

`src/plugins/emoji/` — explicit-trigger emoji search:

| Query | Result |
|---|---|
| `emoji fire` | 🔥 first (exact name match), then related |
| `:rocket:` / `:fire` | shortcode form, same ranking |
| `fire` (no prefix) | nothing — never hijacks plain searches |

- Index is generated at load from `unicodedata` symbol codepoints
  in the emoji blocks (~2k entries, no network/data file), plus a
  small alias table for natural short names (`smile`, `heart`, …).
  ZWJ sequences (👨‍💻) are v1-out-of-scope.
- Ranking: exact name/slug > name prefix > all-terms > any-term,
  capped at 12 results.
- Enter copies the emoji character; Alt+Enter copies its
  `:shortcode:`. Icon + search-bar icon: shipped `emoji.svg`.

### 9g. Clipboard History (cliphist)

`src/plugins/clipboard/` — a reader over the external
[cliphist](https://github.com/sentriz/cliphist) store, **not** a
watcher of its own:

- **Optional dependency**: requires `cliphist` on PATH with its
  watcher running (`cliphist-paste.service`). Without it the
  plugin is dormant (`search()` → `[]`, one warning logged) —
  never breaks the daemon or other plugins. Same graceful pattern
  as currency without rates.
- **Trigger**: `clip`/`cp` (recent entries) or `clip <words>` /
  `cp <words>` (case-insensitive, all-words substring filter,
  newest first, capped at 12). Plain queries never trigger it.
- **Data**: `cliphist list` output parsed in-process and cached
  for 0.5s (per-keystroke subprocess would flicker); previews are
  the result titles. Binary/image entries (`[[ binary data … ]]`)
  are skipped — text only in v1. Persistence/privacy are
  cliphist's existing choices (DB under `~/.cache/cliphist/`),
  not re-decided here.
- **Activation**: Enter = `cliphist decode <id>` piped back to the
  clipboard (`wl-copy`/`xclip`/`xsel`), Alt+Enter = preview line.
- **`clear_cache()`** runs `cliphist wipe` — a *total* history
  wipe, not just what this plugin saw — and returns the DB size
  freed for the `neoscope clear-cache` summary.
- **Ctrl+D deletes** the selected entry (`cliphist delete` with the
  id on stdin — an id *argument* is silently ignored by cliphist;
  manifest `keybindings` + `handle_action`, §7b); the list refreshes
  in place with the selection preserved.

### 9h. Window Switcher (KWin)

`src/plugins/window/` — lists and focuses open windows on KDE Plasma
by talking to KWin's `WindowsRunner` (`org.kde.krunner1` on
`/WindowsRunner`) through `busctl` (systemd, always present):

| Query | Result |
|---|---|
| `/w`, `/win`, `/window` | all open windows (KWin's empty-query listing) |
| `/w firefox`, `/win security` | title/app-substring filtered by KWin |
| `win`/`w/` (legacy) | also accepted for compatibility |

- `Match(query)` returns `a(sssida{sv})`; the plugin parses
  `busctl --user --json=short` output and keeps `(matchId, text)`,
  splitting `Title - App` for the subtitle. Capped by
  `options.limit` (default 8), cached per query for 0.5s.
- **Enter** runs `Run(matchId, "")` — `Actions()` is empty, so `""`
  is KWin's default action (activate/focus the window). Overlay then
  hides via the normal activation path.
- **Plasma-only**: without KWin on the session bus nothing matches
  (dormant, like clipboard without cliphist); other desktops are
  unaffected. `busctl` missing → one warning, dormant.
- No `clear_cache` payload (in-memory query cache only, returns 0).

### 9i. Audio Sink

`src/plugins/audio/` — switch the default audio output:

| Query | Result |
|---|---|
| `/sink`, `/audio` | all sinks, current default first (● marker) |
| `/sink headphones`, `/audio usb` | filtered by description or device name |
| `sink …`, `audio …` | legacy bare forms (still work during transition) |

Command-style `/` prefixes are the convention for the extra
(non-core-search) plugins; core search plugins (Google, Calculator,
Converter, apps) keep their own symbolic triggers.

- **Data**: `pactl -f json list sinks` (+ `pactl get-default-sink`),
  falling back to `pactl list short sinks` (old pactl) and then
  `wpctl status` parsing (wireplumber). Cached 0.5s.
- **Activation**: Enter = `set-default-sink` **and** move all playing
  streams onto it; Alt+Enter = set default only; **Ctrl+D** =
  `set-sink-mute … toggle` (manifest `keybindings`, §7b; overlay stays
  open and the list refreshes).
- Subtitle shows state, volume, mute and the available actions.
- Dormant when neither `pactl` nor `wpctl` exists; no other plugin is
  affected. No daemon/QML changes needed.

### 9j. Tmux Sessions

`src/plugins/tmux/` — jump to running tmux sessions:

| Query | Result |
|---|---|
| `/tmux`, `/mx` | all sessions (windows count, attached flag, last activity) |
| `/tmux work`, `/mx api` | filtered by session name |
| `tmux …`, `mx …` | bare aliases kept for convenience |

- **Data**: `tmux list-sessions -F` (tab-separated name/windows/attached/activity),
  cached 0.5 s. No server running → no results (silent).
- **Activation**: Enter switches the most recently active attached
  tmux client to the session (`switch-client -c <tty> -t <name>`; the
  daemon has no `$TMUX`, so clients are read from
  `tmux list-clients`), or attaches in a terminal (kitty →
  `$TERMINAL` → `xdg-terminal-exec`) when no client is attached;
  Alt+Enter always attaches in a new terminal window.
- **Ctrl+D** kills the selected session (manifest `keybindings`,
  §7b). Sessions with an attached client are **refused** (logged
  warning, key falls through) so the overlay can't kill your own
  shell; the list refreshes after a successful kill.
- Dormant without `tmux`; no daemon/QML changes needed.

### 9k. Command Line

`src/plugins/commandline/` — run **registered commands only**. There is
no arbitrary shell: the query only filters the registered-command list.

| Query | Result |
|---|---|
| `/cmd` | all registered commands |
| `/cmd <words>` | commands whose id/title/description/plugin match every word |

- **Registry:** the daemon passes registered-command metadata
  (`ctx["commands"]`: `id`, `plugin`, `description`, `dangerous`) to
  `search()`. This plugin registers its defaults in `setup(api)` via
  `api.register_command(..., dangerous=...)`; other plugins may register
  more the same way and they appear under `/cmd` too (executed through
  the daemon `command` IPC dispatch).
- **Defaults:** Reboot (`systemctl reboot`), Power Off
  (`systemctl poweroff`), Lock Screen (`loginctl lock-session`),
  Clear Cache (below). Power/lock outcomes depend on systemd/logind and
  polkit policy; failures are logged, never fatal.
- **Confirmation (dangerous):** Reboot, Power Off, and Lock Screen are
  `dangerous=True` (Clear Cache runs immediately) and their rows carry an
  amber `⚠ Danger` warning badge (`ui.row.badgeTone: "warning"`).
  Pressing Enter on one only *arms* it: this plugin binds `Return` via
  manifest `keybindings` to `handle_action`, which keeps the overlay
  open and refreshes the list to a single `Confirm: …?` row (one-time
  nonce; while armed `/cmd` is confirm-only). Pressing Enter again
  executes only when the nonce matches a live arm, then hides the overlay.
  The 10s arm survives the overlay being hidden/reopened (blur or toggle)
  within the window; mouse-click activation (`activate()`) arms and closes
  as usual, and reopening `/cmd` within the window shows the same confirm row.
  Arming expires automatically. For commands owned by other plugins the arm also
  registers a daemon-side token (`arm_command` IPC), and the daemon's
  `command` handler refuses dangerous execution without a valid,
  unexpired token — direct `neoscope command <name>` IPC/CLI invocation
  therefore cannot bypass confirmation.
- **Clear Cache:** clears every plugin's `clear_cache()` hook (same as
  `neoscope clear-cache`) **and rebuilds the app index** in the daemon
  (`load_desktop_apps()`), so newly installed apps appear and removed
  apps are pruned without a daemon restart. Runs immediately (no confirm),
  hides the overlay, and sends a `notify-send` summary. The daemon response
  includes the rebuilt app count.
- Dormant actions: missing `systemctl`/`loginctl` logs a warning and
  no-ops that command; listing still works.

## 10. Testing a plugin

1. `python3 -m py_compile src/neoscope src/backend/*.py src/plugins/<id>/plugin.py`
2. `pyright src/neoscope src/backend src/plugins/<id>` and
   `ruff check src/neoscope src/backend src/plugins/<id>` stay clean.
3. Restart/reload the daemon (`systemctl --user restart neoscope.service`
   or `neoscope reload`), open the overlay, type a query with
   and without app matches; try Enter and Alt+Enter (and any
   `keybindings` you declared, plus `neoscope clear-cache` if you
   implemented `clear_cache`).
4. Break it on purpose once (bad manifest, exception in `search`)
   and confirm the daemon logs a warning and keeps working.

## 11. Troubleshooting

| Symptom | Likely cause |
|---|---|
| Plugin results never appear | `enabled: false` in manifest or config override; `showWhen: "no_results"` while apps match; `search()` returned `[]`. Check `journalctl --user -u neoscope.service` for “Skipping plugin …”. |
| “Skipping plugin …” in journal | Manifest id ≠ directory name, `api` mismatch, import error, or missing `search`/`activate`. |
| Icon missing (generic shown) | Relative asset not inside the plugin dir, or unreadable SVG/PNG. Theme names must exist in the icon theme. |
| Alt+Enter opens normal window | Default browser detection found an unknown browser for private flags (see §9 log warning), or `$BROWSER` points at a wrapper script whose name hides the real browser. |
| Prefix query shows nothing | Check that plugin's trigger table in §9: prefixes are exact (`/w`, `clip`, `cp`, `/yt`, `emoji`, `:`), and some need a space (`/yt lofi`) or a closing form (`:fire`). Legacy `win`/`w/`/`yt` are also accepted. |
| `Ctrl+D` does nothing | A clipboard result must be selected (bindings are scoped per plugin, §7b) and `cliphist` must be installed. |
| Window plugin empty | KDE Plasma only: KWin must be on the session bus and `busctl` present (§9h). |
| Currency conversion missing | No rates cached yet (first fetch is background), offline, or `currency` disabled (§9c). Units still work. |
| Clipboard plugin dormant | `cliphist` not on PATH or its watcher service not running (§9g). |
| Search-bar icon doesn't swap | The selected result's plugin must declare `searchBarIcon` (manifest or per result, §7a). |
| `clear-cache` shows `0 B` | Caches were empty (fresh daemon, no color searches yet) — sizes are what was actually freed (§5). |
| Edits to a plugin not applied | Run `neoscope reload` (or restart the daemon); modules are re-imported on reload. |

## 12. Roadmap (intentionally out of scope for API 1)

- User plugin directory (`~/.config/neoscope/plugins/`) in addition
  to the repo-bundled ones.
- Async/streaming `search()` for network-backed plugins.
- Per-result scores to interleave plugin results with apps instead
  of strict append-after-apps ordering.
- A `neoscope plugins` CLI to list/load/unload at runtime.
