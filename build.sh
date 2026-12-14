#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Volumes/BACKUP8TB2/Applications/Xcode.app ]; then
  export DEVELOPER_DIR=/Volumes/BACKUP8TB2/Applications/Xcode.app/Contents/Developer
fi
xcodebuild -project Restore.xcodeproj -scheme Restore -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath "$PWD/build" CODE_SIGN_IDENTITY=- build
codesign --verify --strict --deep build/Build/Products/Release/Restore.app
