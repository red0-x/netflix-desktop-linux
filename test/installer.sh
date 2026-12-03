#!/usr/bin/env bash
# Run: bash test/installer.sh
# Both scripts must refuse unsafe APP_DIR values, and install.sh a non-wvcus version.
# rm, mv and curl are stubbed, so even a broken guard deletes and downloads nothing.
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home"
for cmd in rm mv curl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$cmd" "$tmp" > "$tmp/bin/$cmd"
  chmod +x "$tmp/bin/$cmd"
done

fail=0
refuses() { # refuses <script> <APP_DIR> [VAR=value...]
  local script=$1 dir=$2
  shift 2
  if env "$@" HOME="$tmp/home" APP_DIR="$dir" PATH="$tmp/bin:$PATH" bash "$script" >/dev/null 2>&1; then
    echo "FAIL: $script accepted APP_DIR='$dir' $*"
    fail=1
  fi
}

for dir in / /home "$tmp" "$tmp/home" "$tmp/home/" "$tmp/home/x/../.." relative/dir \
  "$tmp/home/a\"b" "$tmp/home/100%"; do
  refuses install.sh "$dir"
  refuses uninstall.sh "$dir"
done
refuses install.sh "$tmp/home/app" ELECTRON_VERSION=42.11.10

if [ -e "$tmp/calls" ]; then
  echo "FAIL: a guard let these commands run:"
  cat "$tmp/calls"
  fail=1
fi
[ "$fail" = 0 ] && echo "installer guards ok"
exit "$fail"
