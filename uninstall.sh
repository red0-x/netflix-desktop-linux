#!/usr/bin/env bash
# Removes the app, its launcher entry and (optionally) the saved profile.
set -euo pipefail

APP_DIR="${APP_DIR:-$HOME/.local/opt/netflix-desktop}"
DESKTOP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# APP_DIR is deleted, so refuse anything that is not a dedicated directory.
check_app_dir() {
  case "$APP_DIR" in
    /*) ;;
    *) die "APP_DIR must be an absolute path: '$APP_DIR'" ;;
  esac
  case "$APP_DIR" in
    *[\"\`\$%\\]* | *$'\n'*) die "APP_DIR must not contain quotes, \$, %, \\ or newlines" ;;
  esac
  APP_DIR="$(realpath -m -- "$APP_DIR")"
  case "$APP_DIR" in
    /*/*) ;;
    *) die "APP_DIR is too close to the filesystem root: '$APP_DIR'" ;;
  esac
  case "$(realpath -m -- "$HOME")/" in
    "$APP_DIR"/*) die "APP_DIR must not be \$HOME or one of its parents: '$APP_DIR'" ;;
  esac
}
check_app_dir

rm -rf "$APP_DIR"
rm -f "$DESKTOP_DIR/netflix-desktop.desktop"
update-desktop-database "$DESKTOP_DIR" >/dev/null 2>&1 || true

if [[ "${1:-}" == "--purge" ]]; then
  rm -rf "$HOME/.config/Netflix"
  echo "Removed app and profile."
else
  echo "Removed app. Profile kept at ~/.config/Netflix (use --purge to delete)."
fi
