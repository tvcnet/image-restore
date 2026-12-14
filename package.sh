#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
app=build/Build/Products/Release/Restore.app
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
mkdir -p dist
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
mkdir "$stage/image"
ditto "$app" "$stage/image/Restore.app"
ln -s /Applications "$stage/image/Applications"
disk="$stage/Restore-$version.dmg"
hdiutil create -volname "Restore $version" -srcfolder "$stage/image" -format UDZO "$disk"
# Some macOS versions leave the temporary writer attached after create.
python3 - "$disk" <<'PYTHON'
import plistlib, subprocess, sys
for image in plistlib.loads(subprocess.check_output(["hdiutil","info","-plist"]))["images"]:
    if image["image-path"] == sys.argv[1] and image.get("writeable"):
        device = next(item["dev-entry"] for item in image["system-entities"]
                      if item.get("content-hint") == "GUID_partition_scheme")
        subprocess.run(["hdiutil","detach",device],check=True)
PYTHON
hdiutil verify "$disk"
hdiutil attach -readonly -nobrowse -plist "$disk" >"$stage/mount.plist"
mount=$(python3 - "$stage/mount.plist" <<'PYTHON'
import plistlib, sys
with open(sys.argv[1],"rb") as file:
    print(next(item["mount-point"] for item in plistlib.load(file)["system-entities"] if "mount-point" in item))
PYTHON
)
trap 'hdiutil detach "$mount"' EXIT
codesign --verify --deep --strict "$mount/Restore.app"
test "$(readlink "$mount/Applications")" = /Applications
for model in Clean Color; do
    test -d "$mount/Restore.app/Contents/Resources/Models/$model.mlmodelc"
done
hdiutil detach "$mount"
trap - EXIT
# Swap bundles on the same volume and retain the previous release.
python3 - "$stage" <<'PY'
import ctypes, os, sys
from pathlib import Path
stage = Path(sys.argv[1])
app = stage / 'image/Restore.app'
target = Path('dist/Restore.app')
if target.exists():
    lib = ctypes.CDLL(None,use_errno=True)
    if lib.renamex_np(os.fsencode(app),os.fsencode(target),2):
        raise OSError(ctypes.get_errno(),'Could not swap Restore bundles')
    print('Previous app saved in',app)
else:
    app.rename(target)
PY
mv "$disk" dist/
shasum -a 256 "dist/Restore-$version.dmg"
