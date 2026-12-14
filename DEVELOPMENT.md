# Developer notes

## Development

Open [Restore.xcodeproj](Restore.xcodeproj) for the bundled application. Run the following from this directory to build with Xcode and test with Swift Package Manager.

```sh
./build.sh
./test.sh
./preview.sh
./benchmark.sh
./package.sh
```

The scripts use the external Xcode installation when available and respect an existing DEVELOPER_DIR. The Xcode product is under `build/Build/Products/Release/`. Run `./package.sh` to build, mount and verify the DMG, then update `dist/`. It retains the previous app in a unique folder under `build/`. The Swift package runs the tests. The preview script renders standalone SwiftUI views into `build/`. The format test uses cwebp to generate its WebP fixture.

## Adjustment previews

Restore uses Core Image on Metal when available. Both preview and export use the same blend operations. For images over 1,600 pixels on the longest edge, Restore prepares a smaller copy for slider adjustments. After a 120 ms pause, it renders the full image and enables export. Small images update at full size. The app keeps the original until the user chooses a new photo.

Run `./benchmark.sh path/to/scan.tiff` to compare the sample and a scan. The script times 20 warm strength changes, including access to the rendered pixels. It excludes model inference, preview preparation, event handling and screen drawing. On this M4 Pro, the 6,000 × 4,000 test scan took a median 5.5 ms per preview blend and 98.6 ms for a full blend.

## Local verification

December 13, 2026. Apple silicon, macOS 15.7.3, Xcode 26.3 (17C529), Swift 6.2.4. Deployment target macOS 13. The XCTest cases cover sample sizes, JPEG, TIFF and PNG round trips, original and hard-link protection, additional codecs, invalid files, input limits, automatic mode selection, transparency, cancellation, metadata filtering, rapid strength changes and stale results. The 720 × 960 portrait exports at 1440 × 1920 with 2× enlargement.

Input limits are 128 MiB and 24 MP. Output supports up to 96 MP. Both have a 16,384 pixel limit per side. In v0.3, two 6000 × 4000 test TIFFs, including a tiled sample photo, were enlarged to 12000 × 8000 and decoded successfully after PNG, JPEG and TIFF export. Exports over 24 MP exceed the input limit. This is an ad hoc signed local build. Testing on macOS 13, a disconnected clean Mac, VoiceOver and the full Finder and Save panel workflows remains open. Before distribution, review the changes with Codex Security, check asset rights, test larger scans separately, sign with Developer ID and notarize.
