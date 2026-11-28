# Reelflow

A lightweight native macOS app for photo and video slideshows. Built with Swift, AppKit, and AVPlayer, with no third-party dependencies.

| Light | Dark |
| --- | --- |
| ![Reelflow welcome screen in light mode](docs/welcome-light.png) | ![Reelflow welcome screen in dark mode](docs/welcome-dark.png) |

<details>
<summary>Playback preview</summary>

![Reelflow playback with compact controls](docs/demo.png)

*Original procedural demo artwork.*

</details>

## Features

- A welcoming start screen with quick folder selection.
- Select multiple folders and include media from subfolders.
- Play photos and videos together with smooth crossfade transitions.
- Skip individual items or jump to the next selected folder.
- Seek through videos with a draggable progress bar.
- Adjust photo display duration and optionally resize the window to fit media.
- Remember settings between launches.
- Light, dark, or system appearance, switchable in Settings.
- English and Simplified Chinese; follow the system language or switch instantly in Settings.
- Full-screen playback and keyboard shortcuts.
- Native Liquid Glass controls on macOS 26+, with a blur fallback on older systems.
- Preload the next item while keeping the cache bounded.

Video format support depends on macOS. Animated images display their first frame.

## Download

Download the ZIP from [GitHub Releases](https://github.com/Taragryen/reelflow/releases/latest), unzip it, and drag **Reelflow.app** to **Applications**. Free and open source; no account or payment required.

The universal build targets Apple Silicon and Intel Macs running macOS 13 or later. Tested on Apple Silicon with macOS 27; Intel and older macOS versions have not been runtime-tested.

**Unsigned developer release:** the app is ad-hoc signed, not signed with a Developer ID or notarized by Apple. macOS may block its first launch. If you trust this download, try opening it, then go to **System Settings → Privacy & Security → Open Anyway**, if available. See [Apple’s instructions](https://support.apple.com/en-us/102445). Do not disable Gatekeeper globally. Managed Macs may prohibit opening it.

## Language

Open the gear button → **Language** to choose **Follow System**, **English**, or **简体中文**. App text updates immediately without interrupting playback, and the choice is saved. Native system dialogs retain the language selected by macOS.

## Build and run

Requires macOS 13 or later to run, and Apple's command-line tools with the macOS 27 SDK to build.

```sh
bash build.sh
open build/Reelflow.app
```

The default build uses your Mac's architecture. Use `bash build.sh universal` for both architectures, or `bash release.sh` to build a ZIP and SHA-256 checksum. Builds use ad-hoc signing and are not notarized.

## Shortcuts

| Key | Action |
| --- | --- |
| Space | Play / pause |
| ← / → | Previous / next item |
| F | Toggle full screen |
| Esc | Exit full screen |
| ⌘O | Select folders |
| ⌘Q | Quit |

## License

MIT. The app icon was generated with OpenAI's image generation tool.
