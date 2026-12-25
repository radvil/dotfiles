# ADR (draft): plugin-supplied QML slots

Status: **ACCEPTED 2026-12-26** — developer approved the recommendations below (C1).
Scope: how trusted local plugins may contribute QML to the overlay without
core changes. No runtime code in this task.

## Context

- Plugins already run trusted local Python (`importlib` exec). QML therefore
  adds a new *failure* boundary (load/bind errors, layout, UI-thread cost),
  not a new privilege boundary.
- Declarative paths exist and stay the default: `result.ui.searchBar`,
  `result.ui.row`, badges, keybindings/actions/commands. Preview was removed.
- Today QML is core-owned only (`ui/Main.qml`, `ui/components/*`); plugins
  cannot supply components.

## Decisions needed

### D1. Opt-in mechanism
Options:
- **A. `api.register_ui_slot(slot, relative_path)` in `setup(api)`** (recommended)
  — mirrors `register_search_provider`/commands; validated at resolve time.
- B. Manifest declaration (`ui: {"qml": {"<slot>": "<file>"}}`) — declarative,
  but splits registration across two places and needs manifest schema work.

### D2. API level
- **A. New `api: 3`** (recommended): QML-slot registration requires api ≥ 3;
  api 1/2 plugins unchanged. Clear capability gate in `neoscope plugins`.
- B. Extend api 2 silently: no compat break in practice, but no version signal.

### D3. Slots (allowlist in core; unknown slots rejected with warning)
Recommended order:
1. **Detail panel slot** (`detail`) — selected result only, low frequency,
   safest first prototype (e.g. enlarged color swatch / clipboard image).
2. **Searchbar decoration slot** (`searchbar`) — selected result only.
3. **Row delegate slot** (`row`) — deferred: per-row instantiation cost must
   be measured before committing.

### D4. Context surface passed to plugin QML
Read-only properties on the loaded component instance:
- `result` (normalized result map), `payload` (result payload),
- `themePal` (palette map) + `uiScale` (number), mirroring `Theme` singleton.
Explicitly **not** passed: the `backend` object, daemon internals, `PluginAPI`.
Plugin assets: relative files inside the plugin dir only (loaded via
`file://` URL resolved by the loader); no remote/network URLs.
Interaction in v1: display-only. Actions stay on existing paths
(Enter/Alt+Enter activate, plugin keybindings/actions) — no new write surface.

### D5. Isolation, errors, reload
- Load via `QQmlComponent` inside a `Loader` in the core slot container.
- `status === Error` (or binding errors) → hide loader, fall back to the
  existing declarative rendering (or nothing); daemon must survive and the
  failure is logged with plugin + slot name.
- Registration validated at resolve time: file must exist inside the plugin
  dir, slot must be allowlisted; invalid registrations dropped with warning.
- `reload_config` re-resolves plugins and the loader source is rebound, so
  edited QML takes effect without daemon restart; a broken edit degrades to
  fallback instead of a blank overlay.
- Cost guard: detail/searchbar slots instantiate for the selected result
  only; row slot (if ever) must be measured before enabling.

## Recommendation (summary) — ACCEPTED

D1-A (`api.register_ui_slot`) + D2-A (`api: 3`) + D3 order above (detail
first) + D4 read-only surface, display-only v1 + D5 isolation rules.
First prototype (C2): `detail` slot only, one bundled demo plugin, fallback
to no panel on any load/bind error, `neoscope plugins` reports QML slots.
No extra config kill-switch: registration itself is the opt-in, and invalid
or broken slots degrade to fallback.

## Decisions recorded

1. D1: **A** — `api.register_ui_slot(slot, relative_path)` in `setup(api)`.
2. D2: **A** — new `api: 3`; QML slots require api ≥ 3.
3. D3: detail-first; C2 demo plugin choice deferred to C2 task planning.
4. D4: display-only v1; read-only `result`/`payload`/`themePal`/`uiScale`.
5. D5: reload-without-restart + fallback-on-error; no extra kill-switch.
