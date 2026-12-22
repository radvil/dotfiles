#!/usr/bin/env bash
set -euo pipefail

# === Parse args ===
DRY_RUN=0
BACKUP_FILE=""

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$(dirname "$SCRIPT_DIR")/src/assets"

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    *.tar.gz) BACKUP_FILE="$arg" ;;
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

# === Default to latest if not provided ===
if [[ -z "$BACKUP_FILE" && -d "$BACKUP_DIR" ]]; then
  BACKUP_FILE="$(find "$BACKUP_DIR" -maxdepth 1 -name 'plasma-assets-backup-*.tar.gz' -type f | sort | tail -n 1)"
fi

# === Check backup file ===
if [[ -z "$BACKUP_FILE" || ! -f "$BACKUP_FILE" ]]; then
  log_error "Backup file not found: ${BACKUP_FILE:-<none in $BACKUP_DIR>}"
  exit 1
fi

# === Start restore ===
log_info "Restoring Plasma assets from:"
echo "  → $BACKUP_FILE"

if [[ $DRY_RUN -eq 1 ]]; then
  echo
  log_info "[DRY-RUN] Would extract to:"
  echo "  → /"
  echo
  log_info "[DRY-RUN] Contents of archive:"
  tar -tzf "$BACKUP_FILE"
  exit 0
fi

# === Actual Restore ===
# Archives store absolute paths without the leading '/', so '/' is the root.
log_info "Extracting archive..."
tar -xzf "$BACKUP_FILE" -C "/"

log_success "Restore complete!"
