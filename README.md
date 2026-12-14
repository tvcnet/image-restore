# Restore for Mac

Restore and compare old photos on an Apple silicon Mac. Reduce noise, estimate colors, or enlarge a scan up to 2×. The included models run offline.

[Download the macOS preview](https://github.com/tvcnet/image-restore/releases) · [Project website](https://tvcnet.github.io/image-restore/) · [Report an issue](https://github.com/tvcnet/image-restore/issues/new/choose)

![Restore editor showing an original photo next to the colorized result](docs/assets/editor.jpg)

## Get started

1. Open a JPEG, PNG, TIFF, HEIC, or WebP image. You can also drop a photo onto the window or paste one from the clipboard.
2. Choose **Restore**, **Colorize**, or **Enlarge**. **Automatic** uses the image size to choose between Restore and 1.6× enlargement.
3. Drag the comparison divider or hold Space to see the original. Use the strength sliders to adjust the result.
4. Export a separate PNG, JPEG, or lossless LZW TIFF. JPEG and TIFF offer an option to retain selected photo details. GPS tags are excluded.

The preview targets Apple silicon and macOS 13 or later. The DMG uses an ad hoc signature and has no Apple notarization. macOS may block it at first launch. You can also build and run from Xcode.

## Build and test

Use Xcode and Git LFS on an Apple silicon Mac. Install WebP tools (`brew install webp`) to exercise the WebP import fixture.

```sh
git lfs install
git clone https://github.com/tvcnet/image-restore.git
cd image-restore
git lfs pull
./test.sh
./build.sh
```

The application bundle is under `build/Build/Products/Release/`. Run `./package.sh` to build and verify a local DMG. See the [developer notes](DEVELOPMENT.md) for limits, benchmarks, and packaging details.

## Credits

Developed by Jim Walker, @hackrepair.

Never for sale. But your [donation](https://hackrepair.com/donations/buy-jim-a-coffee) is appreciated

See the [photo credits](PHOTO-CREDITS.md) and [model notices](Resources/Models/NOTICE.txt) for third-party attributions and terms. The Restore source is available for review. A separate open-source license for the application code has yet to be selected.
