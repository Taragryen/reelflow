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

Requires Apple’s command-line tools with the macOS 27 SDK.

```sh
bash build.sh
open build/Reelflow.app
```

## License

[MIT](LICENSE)
