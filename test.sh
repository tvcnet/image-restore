#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Volumes/BACKUP8TB2/Applications/Xcode.app ]; then
  export DEVELOPER_DIR=/Volumes/BACKUP8TB2/Applications/Xcode.app/Contents/Developer
fi
mkdir -p build/fixtures
for format in tiff heic; do
  sips -s format "$format" Resources/opt_grandma_before.jpg --out "build/fixtures/scan.$format" >/dev/null
done
if command -v cwebp >/dev/null; then
  cwebp -quiet Resources/opt_grandma_before.jpg -o build/fixtures/scan.webp
fi
xcrun swift test
