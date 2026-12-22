#!/usr/bin/env bash
set -euo pipefail

log_error() { printf '\033[1;31m[ERROR]\033[0m %s\n' "$1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

print_help() {
  echo "Usage: plasma-tools.sh [option]"
  echo ""
  echo "Options:"
  echo "  --backup-assets     [--dry-run]   Backup Plasma themes, widgets, colors, etc"
  echo "  --backup-configs    [--dry-run]   Backup Plasma user config + SDDM"
  echo "  --backup-all        [--dry-run]   Backup Plasma Configs & UI assets"
  echo "  --restore-assets    [--dry-run]   Restore Plasma themes, widgets, colors, etc"
  echo "  --restore-configs   [--dry-run] [--yes]   Restore Plasma + SDDM config"
  echo "  --restore-all       [--dry-run] [--yes]   Restore Plasma Configs & UI assets"
  echo "  --help                            Show this help message"
}

case "${1:-}" in
  --backup-configs)
    shift
    exec bash "$SCRIPT_DIR/plasma-backup-configs.sh" "$@"
    ;;
  --restore-configs)
    shift
    exec bash "$SCRIPT_DIR/plasma-restore-configs.sh" "$@"
    ;;
  --backup-assets)
    shift
    exec bash "$SCRIPT_DIR/plasma-backup-assets.sh" "$@"
    ;;
  --restore-assets)
    shift
    exec bash "$SCRIPT_DIR/plasma-restore-assets.sh" "$@"
    ;;
  --backup-all)
    shift
    bash "$SCRIPT_DIR/plasma-backup-configs.sh" "$@"
    exec bash "$SCRIPT_DIR/plasma-backup-assets.sh" "$@"
    ;;
  --restore-all)
    shift
    bash "$SCRIPT_DIR/plasma-restore-configs.sh" "$@"
    exec bash "$SCRIPT_DIR/plasma-restore-assets.sh" "$@"
    ;;
  --help | "")
    print_help
    ;;
  *)
    log_error "Unknown option: $1"
    print_help >&2
    exit 1
    ;;
esac
