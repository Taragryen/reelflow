# Reelflow

A lightweight native macOS app for photo and video slideshows. Built with Swift, AppKit, and AVPlayer, with no third-party dependencies.

## Features

- Select multiple folders and include media from subfolders.
- Play photos and videos together with smooth crossfade transitions.
- Skip individual items or jump to the next selected folder.
- Seek through videos with a draggable progress bar.
- Adjust photo display duration and optionally resize the window to fit media.
- Remember settings between launches.
- Full-screen playback and keyboard shortcuts.
- Native Liquid Glass controls on macOS 26+, with a blur fallback on older systems.
- Preload the next item while keeping the cache bounded.

Video format support depends on macOS. Animated images display their first frame. The interface is currently in Simplified Chinese.

## Build and run

Requires macOS 13 or later to run, and Apple's command-line tools with the macOS 27 SDK to build.

```sh
bash build.sh
open build/Reelflow.app
```

The build uses your Mac's architecture and ad-hoc signing. It is not notarized.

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
