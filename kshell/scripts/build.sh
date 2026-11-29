#!/usr/bin/env bash
# Build kshell (release by default).
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-release}"
echo "Building kshell ($CONFIG)…"
swift build -c "$CONFIG"

# Sign with a real identity when there is one. An ad-hoc signature changes on
# every build, and macOS forgets the permissions it gave the old one (calendar
# access for the dashboard, Accessibility for the clipboard's paste).
identity=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: .*\)"/\1/p' | head -1)
if [[ -n "$identity" ]]; then
  codesign --force --sign "$identity" --identifier dev.kayden.kshell ".build/$CONFIG/kshell"
  echo "Signed as $identity"
fi
echo "Done: .build/$CONFIG/kshell"
