#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

# === Log Helpers ===
log_info()    { printf '\033[1;34m[INFO]\033[0m %s\n' "$1"; }
log_success() { printf '\033[1;32m[SUCCESS]\033[0m %s\n' "$1"; }
log_warn()    { printf '\033[1;33m[WARN]\033[0m %s\n' "$1"; }
log_error()   { printf '\033[1;31m[ERROR]\033[0m %s\n' "$1"; }

# === Configuration ===
TIMESTAMP="$(date +%F_%H-%M-%S)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$(dirname "$SCRIPT_DIR")/src/assets"
ARCHIVE_PATH="$BACKUP_DIR/plasma-assets-backup-$TIMESTAMP.tar.gz"
# Same-second runs would otherwise overwrite the previous backup.
n=1
while [[ -e "$ARCHIVE_PATH" ]]; do
  ARCHIVE_PATH="$BACKUP_DIR/plasma-assets-backup-$TIMESTAMP-$n.tar.gz"
  n=$((n + 1))
done

# === Asset Paths ===
ASSETS=(
  "$HOME/.local/share/plasma/desktoptheme"
  "$HOME/.local/share/color-schemes"
  "$HOME/.local/share/aurorae/themes"
  "$HOME/.local/share/plasma/look-and-feel"
  "$HOME/.local/share/wallpapers"
  "$HOME/.local/share/plasma/plasmoids"
  "$HOME/.icons"
)

# Only archive paths that exist; tar would otherwise fail the whole backup.
EXISTING=()
for path in "${ASSETS[@]}"; do
  if [[ -e "$path" ]]; then
    EXISTING+=("$path")
  else
    log_warn "Skipped (not found): $path"
  fi
done

if [[ ${#EXISTING[@]} -eq 0 ]]; then
  log_error "No asset directories found, nothing to back up."
  exit 1
fi

# === Dry-run Mode ===
if [[ $DRY_RUN -eq 1 ]]; then
  log_info "[DRY-RUN] Would create backup archive at:"
  echo "→ $ARCHIVE_PATH"
  echo ""
  log_info "[DRY-RUN] Would include these asset directories:"
  for path in "${EXISTING[@]}"; do
    echo "- $path"
  done
  echo ""
  exit 0
fi

# === Actual Backup ===
mkdir -p "$BACKUP_DIR"

log_info "Creating Plasma assets backup..."
if ! tar -czf "$ARCHIVE_PATH" "${EXISTING[@]}"; then
  log_error "Failed to create archive."
  exit 1
fi

log_success "Backup saved to: $ARCHIVE_PATH"
