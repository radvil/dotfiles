#!/usr/bin/env bash
set -euo pipefail

# === parse args ===
DRY_RUN=0
YES=0
USER_BACKUP=""
SDDM_BACKUP=""

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --yes) YES=1 ;;
    *.tar.gz)
      if [[ -z "$USER_BACKUP" ]]; then
        USER_BACKUP="$arg"
      elif [[ -z "$SDDM_BACKUP" ]]; then
        SDDM_BACKUP="$arg"
      else
        echo "Unknown argument: $arg" >&2
        exit 1
      fi
      ;;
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

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$(dirname "$SCRIPT_DIR")/src/configs"

if [[ -z "$USER_BACKUP" && -d "$BACKUP_DIR" ]]; then
  USER_BACKUP="$(find "$BACKUP_DIR" -maxdepth 1 -name 'plasma-config-backup-*.tar.gz' -type f | sort | tail -n 1)"
fi
if [[ -z "$SDDM_BACKUP" && -d "$BACKUP_DIR" ]]; then
  SDDM_BACKUP="$(find "$BACKUP_DIR" -maxdepth 1 -name 'sddm-config-backup-*.tar.gz' -type f | sort | tail -n 1)"
fi

# === optional backup before restore ===
if [[ $DRY_RUN -eq 1 ]]; then
  echo "[DRY-RUN] Would prompt to back up and run plasma-backup-configs.sh"
elif [[ $YES -eq 1 ]]; then
  bash "$SCRIPT_DIR/plasma-backup-configs.sh"
  log_success "Backup complete."
else
  BACKUP_CONFIRM=""
  read -rp "Do you want to back up your current config before restoring? [Y/n]: " BACKUP_CONFIRM || true
  if [[ "$BACKUP_CONFIRM" != [nN] ]]; then
    bash "$SCRIPT_DIR/plasma-backup-configs.sh"
    log_success "Backup complete."
  else
    log_warn "Skipping backup."
  fi
fi

# === check user config backup ===
if [[ -z "$USER_BACKUP" || ! -f "$USER_BACKUP" ]]; then
  log_error "No user config backup found in $BACKUP_DIR"
  exit 1
fi

echo "Found user backup: $USER_BACKUP"

if [[ $DRY_RUN -eq 1 ]]; then
  echo "[DRY-RUN] Would ask to confirm Plasma restore"
elif [[ $YES -eq 0 ]]; then
  CONFIRM=""
  read -rp "This will overwrite your current Plasma config. Continue? [y/N]: " CONFIRM || true
  if [[ "$CONFIRM" != [yY] ]]; then
    log_error "Aborted."
    exit 1
  fi
fi

# === restore user config ===
if [[ $DRY_RUN -eq 1 ]]; then
  echo "[DRY-RUN] Would stop Plasma shell: kquitapp6 plasmashell"
  echo "[DRY-RUN] Would extract: $USER_BACKUP → /"
  echo "[DRY-RUN] Would start Plasma shell: kstart6 plasmashell"
else
  log_info "Restoring user config files..."
  # Archives store absolute paths without the leading '/', so '/' is the root.
  tar -xzf "$USER_BACKUP" -C "/"

  log_info "Restarting Plasma shell..."
  systemctl --user restart plasma-plasmashell ||
    log_warn "Could not restart plasma-plasmashell; restart it manually (kquitapp6 plasmashell && kstart6 plasmashell)."

  log_success "User config restored!"
fi

# === handle sddm config ===
if [[ -z "$SDDM_BACKUP" || ! -f "$SDDM_BACKUP" ]]; then
  log_warn "No SDDM backup found to restore."
  exit 0
fi

echo "Found SDDM backup: $SDDM_BACKUP"

if [[ $DRY_RUN -eq 1 ]]; then
  echo "[DRY-RUN] Would prompt for sudo to restore SDDM config"
  echo "[DRY-RUN] Would extract $SDDM_BACKUP to temp dir and apply to /etc and /usr/share/sddm/themes"
else
  if [[ $YES -eq 0 ]]; then
    SDDM_CONFIRM=""
    read -rp "Restore SDDM system config from $SDDM_BACKUP? (requires sudo) [y/N]: " SDDM_CONFIRM || true
    if [[ "$SDDM_CONFIRM" != [yY] ]]; then
      log_warn "Skipping SDDM restore."
      exit 0
    fi
  fi

  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR" 2>/dev/null || sudo rm -rf "$TMP_DIR"' EXIT

  log_info "Extracting SDDM config to temp dir..."
  tar -xzf "$SDDM_BACKUP" -C "$TMP_DIR"

  log_info "Applying SDDM config (with sudo)..."
  sudo cp -r "$TMP_DIR/etc/sddm.conf" /etc/ 2>/dev/null ||
    log_warn "Skipped (not in archive): $TMP_DIR/etc/sddm.conf"
  sudo cp -r "$TMP_DIR/etc/sddm.conf.d/" /etc/ 2>/dev/null ||
    log_warn "Skipped (not in archive): $TMP_DIR/etc/sddm.conf.d/"
  sudo cp -r "$TMP_DIR/usr/share/sddm/themes/" /usr/share/sddm/ 2>/dev/null ||
    log_warn "Skipped (not in archive): $TMP_DIR/usr/share/sddm/themes/"

  log_success "SDDM config restored!"
fi
