#!/usr/bin/env bash
set -euo pipefail

# Resolve real script directory even when invoked via ~/.local/bin/lovi-theme symlink
SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE" ]]; do
  DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  [[ "$SOURCE" != /* ]] && SOURCE="$DIR/$SOURCE"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
SCRIPT_PATH="$SCRIPT_DIR/$(basename "$SOURCE")"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/lovi-theme"
KDE_DEFAULT_FILE="$STATE_DIR/kde-default-scheme"
STATE_THEME_FILE="$STATE_DIR/current"

BIN_TARGET="$HOME/.local/bin/lovi-theme"
FISH_COMP_TARGET="$HOME/.config/fish/completions/lovi-theme.fish"

APPS=(kitty alacritty wezterm tmux starship kde)

# ---------------------------------------------------------------------------
# UI / Formatting helpers
# ---------------------------------------------------------------------------
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_BLUE=$'\033[38;5;75m'
  C_GREEN=$'\033[38;5;114m'
  C_YELLOW=$'\033[38;5;221m'
  C_RED=$'\033[38;5;203m'
  C_MAGENTA=$'\033[38;5;176m'
  C_CYAN=$'\033[38;5;117m'
  B_INFO=$'\033[1;30;48;5;75m'
  B_WARN=$'\033[1;30;48;5;221m'
  B_OK=$'\033[1;30;48;5;114m'
  B_ERR=$'\033[1;97;48;5;203m'
  B_DRY=$'\033[1;30;48;5;176m'
else
  C_RESET="" C_BOLD="" C_DIM="" C_BLUE="" C_GREEN="" C_YELLOW="" C_RED="" C_MAGENTA="" C_CYAN=""
  B_INFO="" B_WARN="" B_OK="" B_ERR="" B_DRY=""
fi

badge() {
  local style="$1" label="$2"
  printf '  %s %-7s %s' "$style" "$label" "$C_RESET"
}

log_info()    { printf '%s %s\n' "$(badge "$B_INFO" "INFO")" "$1"; }
log_warn()    { printf '%s %s\n' "$(badge "$B_WARN" "WARN")" "$1"; }
log_success() { printf '%s %s\n' "$(badge "$B_OK" "SUCCESS")" "$1"; }
log_error()   { printf '%s %s\n' "$(badge "$B_ERR" "ERROR")" "$1" >&2; }
log_dry()     { printf '%s %s\n' "$(badge "$B_DRY" "DRY-RUN")" "$1"; }

dim() { printf '%s%s%s' "$C_DIM" "$1" "$C_RESET"; }

print_header() {
  local title="$1" subtitle="${2:-}"
  printf '\n  %s%s◆ %s%s' "$C_BOLD" "$C_CYAN" "$title" "$C_RESET"
  [[ -n "$subtitle" ]] && printf '  %s%s%s' "$C_DIM" "$subtitle" "$C_RESET"
  printf '\n  %s────────────────────────────────────────────────────────────%s\n\n' "$C_DIM" "$C_RESET"
}

print_footer() { printf '\n'; }

# ---------------------------------------------------------------------------
# App Registry & Path Helpers
# ---------------------------------------------------------------------------
app_label() {
  case "$1" in
    kitty)     echo "Kitty" ;;
    alacritty) echo "Alacritty" ;;
    wezterm)   echo "WezTerm" ;;
    tmux)      echo "Tmux" ;;
    starship)  echo "Starship" ;;
    kde)       echo "KDE" ;;
  esac
}

# Theme file path for a given app + theme name
app_theme_path() {
  local app="$1" name="$2"
  case "$app" in
    kitty)     echo "$HOME/.config/kitty/themes/lovi-${name}.conf" ;;
    alacritty) echo "$HOME/.config/alacritty/themes/lovi-${name}.toml" ;;
    wezterm)   echo "$HOME/.config/wezterm/colors/lovi-${name}.lua" ;;
    tmux)      echo "$HOME/.config/tmux/themes/lovi-${name}.conf" ;;
    starship)  echo "$HOME/.config/starship/themes/lovi-${name}.toml" ;;
    kde)       echo "$HOME/.local/share/color-schemes/lovi-${name}.colors" ;;
  esac
}

# Active symlink/config target for each app
app_current_link() {
  case "$1" in
    kitty)     echo "$HOME/.config/kitty/themes/current.conf" ;;
    alacritty) echo "$HOME/.config/alacritty/themes/current.toml" ;;
    wezterm)   echo "$HOME/.config/wezterm/colors/current.lua" ;;
    tmux)      echo "$HOME/.config/tmux/themes/current.conf" ;;
    starship)  echo "$HOME/.config/starship/current.toml" ;;
    kde)       echo "$HOME/.config/kdeglobals" ;;
  esac
}

# Default target (relative where inside repo-symlinked dir, absolute otherwise)
app_default_target() {
  case "$1" in
    kitty)     echo "dark/hahaha-dark.conf" ;;
    alacritty) echo "$HOME/.config/alacritty/themes/default.toml" ;;
    wezterm)   echo "default.lua" ;;
    tmux)      echo "$HOME/.config/tmux/themes/default.conf" ;;
    starship)  echo "themes/default.toml" ;;
    kde)       get_kde_default_scheme ;;
  esac
}

# Target value to symlink when applying lovi-<name>
app_apply_target() {
  local app="$1" name="$2"
  case "$app" in
    kitty)     echo "lovi-${name}.conf" ;;
    alacritty) echo "$HOME/.config/alacritty/themes/lovi-${name}.toml" ;;
    wezterm)   echo "lovi-${name}.lua" ;;
    tmux)      echo "$HOME/.config/tmux/themes/lovi-${name}.conf" ;;
    starship)  echo "themes/lovi-${name}.toml" ;;
    kde)       echo "lovi-${name}" ;;
  esac
}

get_kde_active_scheme() {
  local kdeglobals="$HOME/.config/kdeglobals"
  if [[ -f "$kdeglobals" ]]; then
    awk -F= '/^ColorScheme=/{print $2; exit}' "$kdeglobals" | tr -d '\r'
  fi
}

get_kde_default_scheme() {
  if [[ -f "$KDE_DEFAULT_FILE" ]]; then
    cat "$KDE_DEFAULT_FILE"
  else
    local current
    current="$(get_kde_active_scheme)"
    echo "${current:-BreezeDark}"
  fi
}

save_kde_default_if_needed() {
  local dry_run="$1"
  [[ -f "$KDE_DEFAULT_FILE" ]] && return 0
  local current
  current="$(get_kde_active_scheme)"
  [[ -z "$current" || "$current" == lovi-* ]] && return 0
  if [[ "$dry_run" == "true" ]]; then
    log_dry "Save original KDE ColorScheme '${current}' $(dim "-> $KDE_DEFAULT_FILE")"
  else
    mkdir -p "$STATE_DIR"
    printf '%s\n' "$current" > "$KDE_DEFAULT_FILE"
  fi
}

# Collect all unique theme names across all 6 apps
discover_themes() {
  local -A seen=()
  local dir pattern file base name
  local dirs=(
    "$HOME/.config/kitty/themes/lovi-*.conf"
    "$HOME/.config/alacritty/themes/lovi-*.toml"
    "$HOME/.config/wezterm/colors/lovi-*.lua"
    "$HOME/.config/tmux/themes/lovi-*.conf"
    "$HOME/.config/starship/themes/lovi-*.toml"
    "$HOME/.local/share/color-schemes/lovi-*.colors"
  )
  shopt -s nullglob
  for pattern in "${dirs[@]}"; do
    for file in $pattern; do
      base="$(basename "$file")"
      name="${base#lovi-}"
      name="${name%.*}"
      seen["$name"]=1
    done
  done
  shopt -u nullglob
  printf '%s\n' "${!seen[@]}" | sort
}

should_run_app() {
  local app="$1" only_csv="$2" skip_csv="$3"
  if [[ -n "$only_csv" ]]; then
    [[ ",$only_csv," == *",$app,"* ]] || return 1
  fi
  if [[ -n "$skip_csv" ]]; then
    [[ ",$skip_csv," == *",$app,"* ]] && return 1
  fi
  return 0
}

validate_app_filter() {
  local csv="$1" flag="$2" item valid
  [[ -z "$csv" ]] && return 0
  IFS=',' read -ra items <<< "$csv"
  for item in "${items[@]}"; do
    valid=0
    for a in "${APPS[@]}"; do
      [[ "$item" == "$a" ]] && valid=1 && break
    done
    if [[ "$valid" -eq 0 ]]; then
      log_error "Unknown app '${item}' in ${flag}. Valid apps: ${APPS[*]}"
      exit 1
    fi
  done
}

# ---------------------------------------------------------------------------
# Live reload helpers
# ---------------------------------------------------------------------------
reload_kitty() {
  local conf="$1"
  if pgrep -x kitty >/dev/null 2>&1; then
    if command -v kitty >/dev/null 2>&1; then
      kitty @ --to unix:/tmp/kitty set-colors --all --configured "$conf" >/dev/null 2>&1 || true
    fi
    pkill -SIGUSR1 -x kitty >/dev/null 2>&1 || true
  fi
}

reload_alacritty() {
  local conf="$HOME/.config/alacritty/alacritty.toml"
  if [[ -e "$conf" ]]; then
    # Replacing a symlink in themes/ may not trigger Alacritty's watcher;
    # touching the resolved alacritty.toml forces live_config_reload.
    touch "$(readlink -f "$conf")" >/dev/null 2>&1 || true
  fi
}

reload_tmux() {
  if command -v tmux >/dev/null 2>&1 && tmux list-sessions >/dev/null 2>&1; then
    tmux source-file "$HOME/.config/tmux/themes/current.conf" >/dev/null 2>&1 || true
    tmux refresh-client -S >/dev/null 2>&1 || true
  fi
}

apply_kde_scheme() {
  local scheme="$1"
  if command -v plasma-apply-colorscheme >/dev/null 2>&1; then
    plasma-apply-colorscheme "$scheme" >/dev/null 2>&1
  elif command -v kwriteconfig6 >/dev/null 2>&1; then
    kwriteconfig6 --file kdeglobals --group General --key ColorScheme "$scheme"
  else
    return 1
  fi
}

# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------
cmd_help() {
  print_header "lovi-theme" "Unified theme manager for Kitty, Alacritty, WezTerm, Tmux, Starship & KDE"

  printf '  %sUSAGE%s\n' "$C_BOLD" "$C_RESET"
  printf '    lovi-theme                              %sShow this help%s\n' "$C_DIM" "$C_RESET"
  printf '    lovi-theme list                         %sList available themes and app coverage%s\n' "$C_DIM" "$C_RESET"
  printf '    lovi-theme show <name>                  %sShow all config paths for a theme%s\n' "$C_DIM" "$C_RESET"
  printf '    lovi-theme status                       %sShow currently active theme per app%s\n' "$C_DIM" "$C_RESET"
  printf '    lovi-theme [apply] <name> [options]     %sApply a theme across apps%s\n' "$C_DIM" "$C_RESET"
  printf '    lovi-theme reset [options]              %sRestore original default configs%s\n' "$C_DIM" "$C_RESET"
  printf '    lovi-theme install-to-path              %sInstall lovi-theme to ~/.local/bin%s\n' "$C_DIM" "$C_RESET"
  printf '    lovi-theme uninstall-from-path          %sRemove lovi-theme from ~/.local/bin%s\n\n' "$C_DIM" "$C_RESET"

  printf '  %sOPTIONS%s\n' "$C_BOLD" "$C_RESET"
  printf '    --dry-run             %sPreview changes without modifying files%s\n' "$C_DIM" "$C_RESET"
  printf '    --only <a,b>          %sOnly target specific apps (%s)%s\n' "$C_DIM" "${APPS[*]}" "$C_RESET"
  printf '    --skip <a,b>          %sSkip specific apps%s\n' "$C_DIM" "$C_RESET"
  printf '    -y, --yes             %sSkip confirmation prompt on reset%s\n' "$C_DIM" "$C_RESET"
  printf '    -h, --help            %sShow this help%s\n\n' "$C_DIM" "$C_RESET"

  printf '  %sEXAMPLES%s\n' "$C_BOLD" "$C_RESET"
  printf '    %slovi-theme apply adelina%s\n' "$C_DIM" "$C_RESET"
  printf '    %slovi-theme adelina --dry-run%s\n' "$C_DIM" "$C_RESET"
  printf '    %slovi-theme apply adelina --only kitty,tmux%s\n' "$C_DIM" "$C_RESET"
  printf '    %slovi-theme reset --dry-run%s\n' "$C_DIM" "$C_RESET"
  print_footer
}

cmd_list() {
  local themes=()
  mapfile -t themes < <(discover_themes)

  print_header "Available Lovi Themes" "(${#themes[@]} found)"

  if [[ "${#themes[@]}" -eq 0 ]]; then
    log_warn "No lovi-* theme files found in any configured directory."
    print_footer
    return 0
  fi

  local active=""
  [[ -f "$STATE_THEME_FILE" ]] && active="$(cat "$STATE_THEME_FILE")"

  local name app path found total="${#APPS[@]}" marker badge_str
  for name in "${themes[@]}"; do
    found=0
    for app in "${APPS[@]}"; do
      path="$(app_theme_path "$app" "$name")"
      [[ -f "$path" ]] && ((found+=1))
    done

    if [[ "$name" == "$active" ]]; then
      marker="${C_GREEN}●${C_RESET}"
    else
      marker="${C_DIM}○${C_RESET}"
    fi

    if [[ "$found" -eq "$total" ]]; then
      badge_str="${C_GREEN}${found}/${total} apps${C_RESET}"
    else
      badge_str="${C_YELLOW}${found}/${total} apps${C_RESET}"
    fi

    printf '  %s  %-18s  %s\n' "$marker" "$name" "$badge_str"
  done
  print_footer
}

cmd_show() {
  local name="${1:-}"
  if [[ -z "$name" ]]; then
    log_error "Missing theme name. Usage: lovi-theme show <name>"
    exit 1
  fi

  print_header "Theme Config Paths" "lovi-${name}"

  local app path label missing=0
  for app in "${APPS[@]}"; do
    label="$(app_label "$app")"
    path="$(app_theme_path "$app" "$name")"
    if [[ -f "$path" ]]; then
      log_success "$(printf '%-10s %s' "$label" "$(dim "$path")")"
    else
      log_warn "$(printf '%-10s %s %s' "$label" "Missing" "$(dim "($path)")")"
      ((missing+=1))
    fi
  done

  if [[ "$missing" -gt 0 ]]; then
    printf '\n'
    log_info "$(dim "${missing} config path(s) missing for '${name}'.")"
  fi
  print_footer
}

cmd_status() {
  print_header "Active Theme Status"

  local app label link target active
  for app in "${APPS[@]}"; do
    label="$(app_label "$app")"
    if [[ "$app" == "kde" ]]; then
      active="$(get_kde_active_scheme)"
      if [[ -n "$active" ]]; then
        log_info "$(printf '%-10s %-18s %s' "$label" "$active" "$(dim "~/.config/kdeglobals")")"
      else
        log_warn "$(printf '%-10s %s' "$label" "Unable to read ColorScheme")"
      fi
      continue
    fi

    link="$(app_current_link "$app")"
    if [[ -L "$link" ]]; then
      target="$(readlink "$link")"
      active="$(basename "$target")"
      active="${active%.*}"
      log_info "$(printf '%-10s %-18s %s' "$label" "$active" "$(dim "-> $target")")"
    elif [[ -e "$link" ]]; then
      log_warn "$(printf '%-10s %s %s' "$label" "Not a symlink" "$(dim "($link)")")"
    else
      log_warn "$(printf '%-10s %s %s' "$label" "Not configured" "$(dim "($link)")")"
    fi
  done
  print_footer
}

cmd_apply() {
  local name="" dry_run="false" only_csv="" skip_csv=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) dry_run="true"; shift ;;
      --only)    only_csv="${2:-}"; shift 2 ;;
      --skip)    skip_csv="${2:-}"; shift 2 ;;
      -h|--help) cmd_help; return 0 ;;
      -*)        log_error "Unknown option: $1"; exit 1 ;;
      *)
        if [[ -z "$name" ]]; then
          name="$1"; shift
        else
          log_error "Unexpected argument: $1"; exit 1
        fi
        ;;
    esac
  done

  if [[ -z "$name" ]]; then
    log_error "Missing theme name. Usage: lovi-theme apply <name> [--dry-run]"
    exit 1
  fi

  validate_app_filter "$only_csv" "--only"
  validate_app_filter "$skip_csv" "--skip"

  local title="Applying Theme: ${name}"
  [[ "$dry_run" == "true" ]] && title="Applying Theme (Dry-Run): ${name}"
  print_header "$title"

  local app label src link target applied=0 warnings=0
  for app in "${APPS[@]}"; do
    should_run_app "$app" "$only_csv" "$skip_csv" || continue
    label="$(app_label "$app")"
    src="$(app_theme_path "$app" "$name")"

    if [[ ! -f "$src" ]]; then
      log_warn "$(printf '%-10s Missing theme file %s' "$label" "$(dim "$src")")"
      ((warnings+=1))
      continue
    fi

    if [[ "$app" == "kde" ]]; then
      save_kde_default_if_needed "$dry_run"
      if [[ "$dry_run" == "true" ]]; then
        log_dry "$(printf '%-10s Apply KDE color scheme %s' "$label" "$(dim "lovi-${name}")")"
      else
        if apply_kde_scheme "lovi-${name}"; then
          log_success "$(printf '%-10s Applied %s' "$label" "$(dim "lovi-${name}")")"
          ((applied+=1))
        else
          log_warn "$(printf '%-10s Failed to apply KDE color scheme' "$label")"
          ((warnings+=1))
        fi
      fi
      continue
    fi

    link="$(app_current_link "$app")"
    target="$(app_apply_target "$app" "$name")"

    if [[ "$dry_run" == "true" ]]; then
      log_dry "$(printf '%-10s Link %s %s' "$label" "$(dim "$link")" "$(dim "-> $target")")"
    else
      mkdir -p "$(dirname "$link")"
      ln -sfn "$target" "$link"
      [[ "$app" == "kitty" ]] && reload_kitty "$src"
      [[ "$app" == "alacritty" ]] && reload_alacritty
      [[ "$app" == "tmux" ]] && reload_tmux
      log_success "$(printf '%-10s Applied %s' "$label" "$(dim "-> $target")")"
      ((applied+=1))
    fi
  done

  if [[ "$dry_run" != "true" && "$applied" -gt 0 ]]; then
    mkdir -p "$STATE_DIR"
    printf '%s\n' "$name" > "$STATE_THEME_FILE"
  fi

  printf '\n'
  if [[ "$dry_run" == "true" ]]; then
    log_info "$(dim "Dry-run complete. No files were modified.")"
  elif [[ "$applied" -eq 0 ]]; then
    log_error "No apps were updated for theme '${name}'."
    print_footer
    exit 1
  else
    log_info "Applied '${name}' to ${applied} app(s) $(dim "(${warnings} skipped/missing)")."
  fi
  print_footer
}

cmd_reset() {
  local dry_run="false" assume_yes="false" only_csv="" skip_csv=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) dry_run="true"; shift ;;
      -y|--yes)  assume_yes="true"; shift ;;
      --only)    only_csv="${2:-}"; shift 2 ;;
      --skip)    skip_csv="${2:-}"; shift 2 ;;
      -h|--help) cmd_help; return 0 ;;
      *)         log_error "Unknown option: $1"; exit 1 ;;
    esac
  done

  validate_app_filter "$only_csv" "--only"
  validate_app_filter "$skip_csv" "--skip"

  local title="Resetting to Original Configs"
  [[ "$dry_run" == "true" ]] && title="Resetting to Original Configs (Dry-Run)"
  print_header "$title"

  if [[ "$dry_run" != "true" && "$assume_yes" != "true" ]]; then
    log_warn "This will restore original default themes for selected apps."
    printf '  %sContinue? [y/N]: %s' "$C_BOLD" "$C_RESET"
    local reply=""
    read -r reply
    if [[ ! "$reply" =~ ^[Yy]$ ]]; then
      log_info "$(dim "Reset cancelled.")"
      print_footer
      return 0
    fi
    printf '\n'
  fi

  local app label link target restored=0
  for app in "${APPS[@]}"; do
    should_run_app "$app" "$only_csv" "$skip_csv" || continue
    label="$(app_label "$app")"
    target="$(app_default_target "$app")"

    if [[ "$app" == "kde" ]]; then
      if [[ "$dry_run" == "true" ]]; then
        log_dry "$(printf '%-10s Restore KDE color scheme %s' "$label" "$(dim "$target")")"
      else
        if apply_kde_scheme "$target"; then
          log_success "$(printf '%-10s Restored %s' "$label" "$(dim "$target")")"
          ((restored+=1))
        else
          log_warn "$(printf '%-10s Failed to restore KDE color scheme %s' "$label" "$(dim "$target")")"
        fi
      fi
      continue
    fi

    link="$(app_current_link "$app")"
    if [[ "$dry_run" == "true" ]]; then
      log_dry "$(printf '%-10s Link %s %s' "$label" "$(dim "$link")" "$(dim "-> $target")")"
    else
      mkdir -p "$(dirname "$link")"
      ln -sfn "$target" "$link"
      [[ "$app" == "kitty" ]] && reload_kitty "$HOME/.config/kitty/themes/$target"
      [[ "$app" == "alacritty" ]] && reload_alacritty
      [[ "$app" == "tmux" ]] && reload_tmux
      log_success "$(printf '%-10s Restored %s' "$label" "$(dim "-> $target")")"
      ((restored+=1))
    fi
  done

  if [[ "$dry_run" != "true" ]]; then
    rm -f "$STATE_THEME_FILE"
    printf '\n'
    log_info "Restored ${restored} app(s) to original configuration."
  else
    printf '\n'
    log_info "$(dim "Dry-run complete. No files were modified.")"
  fi
  print_footer
}

cmd_install() {
  print_header "Installing lovi-theme to PATH"

  mkdir -p "$(dirname "$BIN_TARGET")"
  chmod +x "$SCRIPT_PATH"
  ln -sfn "$SCRIPT_PATH" "$BIN_TARGET"
  log_success "Installed binary $(dim "$BIN_TARGET -> $SCRIPT_PATH")"

  local fish_comp_src="$SCRIPT_DIR/lovi-theme.fish"
  if [[ -d "$HOME/.config/fish" && -f "$fish_comp_src" ]]; then
    mkdir -p "$(dirname "$FISH_COMP_TARGET")"
    ln -sfn "$fish_comp_src" "$FISH_COMP_TARGET"
    log_success "Installed Fish completions $(dim "$FISH_COMP_TARGET")"
  fi

  if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    log_warn "$HOME/.local/bin is not in your current PATH."
  fi
  print_footer
}

cmd_uninstall() {
  print_header "Uninstalling lovi-theme from PATH"

  if [[ -L "$BIN_TARGET" || -f "$BIN_TARGET" ]]; then
    rm -f "$BIN_TARGET"
    log_success "Removed $(dim "$BIN_TARGET")"
  else
    log_info "$(dim "Not installed at $BIN_TARGET")"
  fi

  if [[ -L "$FISH_COMP_TARGET" || -f "$FISH_COMP_TARGET" ]]; then
    rm -f "$FISH_COMP_TARGET"
    log_success "Removed Fish completions $(dim "$FISH_COMP_TARGET")"
  fi
  print_footer
}

# ---------------------------------------------------------------------------
# Main Dispatch
# ---------------------------------------------------------------------------
main() {
  if [[ $# -eq 0 ]]; then
    cmd_help
    exit 0
  fi

  case "$1" in
    -h|--help|help)
      cmd_help
      ;;
    list)
      cmd_list
      ;;
    show)
      shift
      cmd_show "$@"
      ;;
    status)
      cmd_status
      ;;
    apply)
      shift
      cmd_apply "$@"
      ;;
    reset)
      shift
      cmd_reset "$@"
      ;;
    install-to-path)
      cmd_install
      ;;
    uninstall-from-path)
      cmd_uninstall
      ;;
    *)
      # Shorthand: `lovi-theme <name> [--dry-run ...]`
      cmd_apply "$@"
      ;;
  esac
}

main "$@"
