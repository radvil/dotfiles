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

log_info()    { printf '\033[1;34m[INFO]\033[0m %s\n' "$1"; }
log_success() { printf '\033[1;32m[SUCCESS]\033[0m %s\n' "$1"; }
log_warn()    { printf '\033[1;33m[WARN]\033[0m %s\n' "$1"; }
log_error()   { printf '\033[1;31m[ERROR]\033[0m %s\n' "$1"; }

TIMESTAMP="$(date +%F_%H-%M-%S)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$(dirname "$SCRIPT_DIR")/src/configs"
USER_BACKUP="$BACKUP_DIR/plasma-config-backup-$TIMESTAMP.tar.gz"
SDDM_BACKUP="$BACKUP_DIR/sddm-config-backup-$TIMESTAMP.tar.gz"
# Same-second runs would otherwise overwrite the previous backup.
n=1
while [[ -e "$USER_BACKUP" ]]; do
  USER_BACKUP="$BACKUP_DIR/plasma-config-backup-$TIMESTAMP-$n.tar.gz"
  n=$((n + 1))
done
n=1
while [[ -e "$SDDM_BACKUP" ]]; do
  SDDM_BACKUP="$BACKUP_DIR/sddm-config-backup-$TIMESTAMP-$n.tar.gz"
  n=$((n + 1))
done

USER_PATHS=(
  "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"
  "$HOME/.config/plasmarc"
  "$HOME/.config/kdeglobals"
  "$HOME/.config/ksplashrc"
  "$HOME/.config/kscreenlockerrc"
  "$HOME/.config/powermanagementprofilesrc"
  "$HOME/.config/kwinrc"
  "$HOME/.config/kcminputrc"
  "$HOME/.config/plasma-localerc"
  "$HOME/.local/share/kscreen/"
)

SDDM_PATHS=(
  "/etc/sddm.conf"
  "/etc/sddm.conf.d"
  "/usr/share/sddm/themes"
)

# Only archive paths that exist; tar would otherwise fail the whole backup.
EXISTING=()
for path in "${USER_PATHS[@]}"; do
  if [[ -e "$path" ]]; then
    EXISTING+=("$path")
  else
    log_warn "Skipped (not found): $path"
  fi
done

if [[ ${#EXISTING[@]} -eq 0 ]]; then
  log_error "No config paths found, nothing to back up."
  exit 1
fi

echo ""
log_info "Backing up user Plasma config to: $USER_BACKUP"
echo ""

# Dry-run must be side-effect free: no mkdir, no sudo prompt.
if [[ $DRY_RUN -eq 1 ]]; then
  echo "[DRY-RUN] Would create archive:"
  for path in "${EXISTING[@]}"; do
    echo "  - $path"
  done
  echo "[DRY-RUN] Would copy and package SDDM paths:"
  for path in "${SDDM_PATHS[@]}"; do
    echo "  - $path"
  done
  echo "[DRY-RUN] Would create archive at: $SDDM_BACKUP"
  exit 0
fi

mkdir -p "$BACKUP_DIR"
tar -czf "$USER_BACKUP" "${EXISTING[@]}"
log_success "User backup created: $USER_BACKUP"

log_warn "Checking for sudo access to back up SDDM config..."

if ! sudo -v; then
  log_warn "Skipping SDDM backup — sudo access not granted."
  exit 0
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR" 2>/dev/null || sudo rm -rf "$TMP_DIR"' EXIT

echo ""
log_info "Backing up SDDM files to $TMP_DIR..."
echo ""

for path in "${SDDM_PATHS[@]}"; do
  if [[ -e "$path" ]]; then
    sudo cp -r --parents "$path" "$TMP_DIR" 2>/dev/null
    log_success "Copied path: $path"
  else
    log_warn "Skipped (not found): $path"
  fi
done

sudo tar -czf "$SDDM_BACKUP" -C "$TMP_DIR" .
sudo chown "${USER:-$(id -un)}:${USER:-$(id -un)}" "$SDDM_BACKUP"

log_success "SDDM backup complete: $SDDM_BACKUP"
