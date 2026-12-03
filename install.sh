#!/usr/bin/env bash
# Installs a standalone Netflix desktop app: a small Electron wrapper around
# netflix.com using a Widevine-enabled Electron build (castlabs).
#
# No root required. Everything lands under $HOME.
set -euo pipefail

ELECTRON_VERSION="${ELECTRON_VERSION:-42.11.10+wvcus}"
APP_DIR="${APP_DIR:-$HOME/.local/opt/netflix-desktop}"
DESKTOP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/src"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# APP_DIR is replaced wholesale, so refuse anything that is not a dedicated directory.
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

case "$ELECTRON_VERSION" in
  *+wvcus) ;;
  *) die "ELECTRON_VERSION must be a castlabs Widevine build tagged +wvcus (got '$ELECTRON_VERSION'); plain Electron has no CDM" ;;
esac

case "$(uname -m)" in
  x86_64 | amd64) ARCH=x64 ;;
  *) die "only x86_64 is supported (castlabs publishes no other Linux build)" ;;
esac

command -v curl >/dev/null || die "curl is required"
command -v unzip >/dev/null || die "unzip is required"
command -v sha256sum >/dev/null || die "sha256sum is required"

RELEASE="https://github.com/castlabs/electron-releases/releases/download/v${ELECTRON_VERSION}"
ZIP="electron-v${ELECTRON_VERSION}-linux-${ARCH}.zip"

echo "Downloading Electron ${ELECTRON_VERSION} (Widevine build)..."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

curl -fL --progress-bar -o "$TMP/electron.zip" "$RELEASE/$ZIP"

# Verify against the release's SHASUMS256.txt, or ELECTRON_SHA256 when set (offline mirrors).
if [ -n "${ELECTRON_SHA256:-}" ]; then
  EXPECTED="$ELECTRON_SHA256"
else
  curl -fsSL -o "$TMP/SHASUMS256.txt" "$RELEASE/SHASUMS256.txt" \
    || die "could not download SHASUMS256.txt for v${ELECTRON_VERSION}; set ELECTRON_SHA256 to the zip's sha256"
  EXPECTED="$(awk -v f="$ZIP" '{ n = $2; sub(/^\*/, "", n) } n == f { print $1; exit }' "$TMP/SHASUMS256.txt")"
  [ -n "$EXPECTED" ] || die "$ZIP is not listed in SHASUMS256.txt"
fi
ACTUAL="$(sha256sum "$TMP/electron.zip" | cut -d' ' -f1)"
[ "$ACTUAL" = "$EXPECTED" ] || die "checksum mismatch for $ZIP (expected $EXPECTED, got $ACTUAL)"

unzip -q "$TMP/electron.zip" -d "$TMP/electron"

# Replace the bundled default app with the Netflix wrapper.
rm -rf "$TMP/electron/resources/app"
mkdir -p "$TMP/electron/resources/app"
cp "$SOURCE_DIR/package.json" "$SOURCE_DIR/main.js" "$TMP/electron/resources/app/"
chmod +x "$TMP/electron/electron"

# Swap the whole tree so an upgrade never keeps files from the previous version.
echo "Installing to $APP_DIR"
mkdir -p "$(dirname "$APP_DIR")"
rm -rf "$APP_DIR.new"
mv "$TMP/electron" "$APP_DIR.new"
rm -rf "$APP_DIR"
mv "$APP_DIR.new" "$APP_DIR"

mkdir -p "$DESKTOP_DIR"
cat > "$DESKTOP_DIR/netflix-desktop.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Netflix
GenericName=Streaming Video
Comment=Netflix in a standalone window (Widevine DRM)
Exec="$APP_DIR/electron" %U
Icon=video-display
Terminal=false
Categories=AudioVideo;Video;Player;
StartupWMClass=Netflix
StartupNotify=true
EOF

update-desktop-database "$DESKTOP_DIR" >/dev/null 2>&1 || true

echo
echo "Done. Launch \"Netflix\" from your app menu, or run:"
echo "  $APP_DIR/electron"
echo
echo "First launch downloads the Widevine CDM (a few seconds). Playback"
echo "starts after that. Your login is kept in ~/.config/Netflix."
