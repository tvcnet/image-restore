# Restore for Mac

Clean up a scan, see exactly what changed, and save a separate copy. Restore runs offline on Apple silicon Macs.

[Download Restore](https://github.com/tvcnet/image-restore/releases/latest) · [Project website](https://tvcnet.github.io/image-restore/) · [Report an issue](https://github.com/tvcnet/image-restore/issues/new/choose)

## Why use Restore?

When an old photo is a record of a person or place, small details matter. In one street-photo test, a generative edit made the image look sharper and added lettering to a storefront post. Restore gives you direct control over noise reduction and sharpening. Use the split viewer to check faces, signs, or other details as you work.

Enlarge uses resampling and sharpening to make a copy up to 2× the original size. Colorize estimates colors, and you can dial the color back. Both run locally, as does noise reduction.

## Watch the one-minute walkthrough

[![Watch How to Restore Old Photos on a Mac on YouTube](docs/assets/tutorial.jpg)](https://youtu.be/G5KnrMsb-Yk)

The video shows how to open a scan, adjust Strength, compare with the original, try color, enlarge, and export. English captions are available.

## Get started

1. Open a JPEG, PNG, TIFF, HEIC, or WebP image. You can also drop a photo onto the window or paste one from the clipboard.
2. Choose **Restore**, **Colorize**, or **Enlarge**. **Automatic** uses the image size to choose between Restore and 1.6× enlargement.
3. Drag the comparison divider or hold Space to see the original. Use the strength sliders to adjust the result.
4. Export a separate PNG, JPEG, or lossless LZW TIFF. JPEG and TIFF offer an option to retain selected photo details. GPS tags are excluded.

**Requirements.** Apple silicon (M1 or later) and macOS 13 Ventura or later. An internet connection is needed for the initial download. The installer uses an ad hoc signature and has no Apple notarization, so macOS may block it at first launch. You can also build and run from Xcode.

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

[Sponsored by TVC.Net](https://tvcnet.com/)

Developed by Jim Walker, @hackrepair.

Never for sale. But your [donation](https://hackrepair.com/donations/buy-jim-a-coffee) is appreciated

[Learn more...](https://tvcnet.github.io/image-restore/)

See the [photo credits](PHOTO-CREDITS.md) and [model notices](Resources/Models/NOTICE.txt) for third-party attributions and terms. The Restore source is available for review. A separate open-source license for the application code has yet to be selected.
