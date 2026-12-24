# Reelflow

A lightweight native macOS app for playing photos and videos from multiple folders as a slideshow.

![Reelflow](docs/welcome-light.png)

## Features

- Select multiple folders, including their subfolders.
- Play photos and videos together with smooth transitions.
- Skip individual items or jump to the next folder.
- Seek through videos and adjust photo display duration.
- Full-screen playback and saved preferences.
- Optional looping: stop at the last item or repeat the playlist.
- Close the slideshow to return to the home screen.

## Download

Download the DMG from [GitHub Releases](https://github.com/Taragryen/reelflow/releases/latest), open it, and drag **Reelflow** to **Applications**. Eject the disk image when finished.

Choose **Reelflow → Check for Updates…** to check GitHub for a newer release. If one is available, choose **View on GitHub** to download it and follow the same installation steps.

Requires macOS 13 or later. Universal build for Apple Silicon and Intel; tested on Apple Silicon with macOS 27.

The app is not notarized. If macOS blocks it, follow [Apple’s instructions](https://support.apple.com/en-us/102445) to open it only if you trust the download.

## Build

Requires Apple’s command-line tools with the macOS 26 SDK or later.

```sh
bash build.sh
open build/Reelflow.app
```

Run `bash Scripts/test.sh` after building to exercise the update checker, media loader, localization, layout and playback.

## Releases

To publish, increase `CFBundleShortVersionString` (for example, `1.5.1`) and increment `CFBundleVersion` in `Info.plist`. Optionally add release notes in `docs/releases/1.5.1.md`. Push the changes to `main`.

The [Release workflow](https://github.com/Taragryen/reelflow/actions/workflows/release.yml) checks that the version is newer than the latest GitHub Release. It builds and verifies the universal DMG and ZIP, runs the regression tests, then creates the version tag and publishes both packages with SHA-256 checksums. If a build fails, fix it and run the workflow manually on `main`. Existing tags are never overwritten.

## License

[MIT](LICENSE)
