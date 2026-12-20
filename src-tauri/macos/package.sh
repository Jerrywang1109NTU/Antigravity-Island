#!/bin/bash
# Bundle a locally built Apple Silicon or Intel binary with its matching server.
set -euo pipefail
cd "$(dirname "$0")/../.."
profile="${1:-release}"
opts=(--ci --bundles app --no-sign --no-binary-patching)
case "$profile" in
    debug) opts+=(--debug);;
    release) :;;
    *) echo "Usage: $0 [debug|release]" >&2; exit 1;;
esac
name="Antigravity Island"
if [ -n "${TAURI_CONFIG:-}" ]; then
    opts+=(--config "$TAURI_CONFIG")
    name="$(node -e 'console.log(JSON.parse(process.env.TAURI_CONFIG).productName || "Antigravity Island")')"
fi
./node_modules/.bin/tauri bundle "${opts[@]}"
app="src-tauri/target/$profile/bundle/macos/$name.app"
cp LICENSE "$app/Contents/Resources/LICENSE-Antigravity.txt"
cp src-tauri/macos/NOTICE.txt "$app/Contents/Resources/NOTICE-Island.txt"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
