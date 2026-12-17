# Whisky-yaagl for macOS

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [日本語](README.ja.md)

An unofficial, independently maintained continuation of Whisky for running Windows games and applications on macOS.

## About

This is a personal, unofficial successor to [Whisky](https://github.com/Whisky-App/Whisky). The upstream Whisky project has announced that it is no longer maintained (see the [Whisky maintenance notice](https://docs.getwhisky.app/maintenance-notice)). This fork continues independently and focuses on newer Wine/DXMT runtimes, more reliable setup, and more frequent compatibility and usability updates.

Compared with the original Whisky, this fork provides newer runtimes and more features, and it is not limited to <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-en-dark.svg"><img src="images/game-1-en.svg" width="113" height="24" align="top"></picture>, <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-en-dark.svg"><img src="images/game-2-en.svg" width="125" height="24" align="top"></picture>, or <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-en-dark.svg"><img src="images/game-3-en.svg" width="124" height="24" align="top"></picture>; it can also run general Windows games and applications. It draws on [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher)'s Wine environment setup and patch approach, with a workflow closer to CrossOver, to make game setup, launch, and day-to-day management easier.

This project is independently maintained by an individual. It is not officially affiliated with the original Whisky or YAAGL projects, and does not represent their positions.

## Screenshots

<p align="center">
  <img src="images/wine-runtimes.png" alt="Wine Runtimes Setup" width="420" />
  <img src="images/create-bottle.png" alt="Create Bottle" width="340" />
</p>

### Main Window

<img src="images/main.png" alt="Main Window" width="720" />

## Project Status

This project is actively maintained and works as of **December 2026**.

| | |
|---|---|
| Build | ![](https://img.shields.io/github/actions/workflow/status/git8e/whisky-yaagl/build.yml) |
| Latest Release | ![](https://img.shields.io/github/v/release/git8e/whisky-yaagl) |
| Last Commit | ![](https://img.shields.io/github/last-commit/git8e/whisky-yaagl) |
| License | ![](https://img.shields.io/github/license/git8e/whisky-yaagl) |

## Main Features

- Runs <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-en-dark.svg"><img src="images/game-1-en.svg" width="113" height="24" align="top"></picture>, <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-en-dark.svg"><img src="images/game-2-en.svg" width="125" height="24" align="top"></picture>, and <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-en-dark.svg"><img src="images/game-3-en.svg" width="124" height="24" align="top"></picture> in isolated per-bottle Wine runtimes, and can also run general Windows games and applications.
- Choose from multiple Wine versions when creating a bottle, with Wine 11.x DXMT runtimes backed by a remote manifest and SHA256 verification.
- Supports some patches from upstream YAAGL, quick HoYoPlay installation, automatic game detection, and automatic launch takeover.
- **One-click Steam installation:** a Steam icon in the main window downloads the official installer and installs it silently into the current bottle; Steam is pinned automatically when detected.
- Per-bottle key macros with bindable mouse side-button triggers.
- Per-bottle GStreamer media support for in-game video and audio.
- Multiple bottles/games at once, separate proxy settings, and APFS clone duplication.
- **FPS unlock for <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-en-dark.svg"><img src="images/game-1-en.svg" width="113" height="24" align="top"></picture> (preview):** requires the recommended Vintner r12 runtime and works only with the supported OS/CN clients. Pick `30 / 60 / 90 / 120 / 144 / 165 / 240`, or type any value from `30` to `240`. Optional background mode drops to 10 FPS while the client is unfocused. The frame-rate worker runs in-process inside the game; older Wine runtimes do not expose FPS unlock.

## System Requirements

- Apple Silicon Mac
- macOS 15 or later

## Is it safe?

Use at your own risk.

## Quick Start

1. Download the latest `whisky-yaagl-<version>.dmg` from `Releases`, open it, drag **whisky-yaagl** onto **Applications**, then eject the DMG.
2. Launch the app from `Applications`; on first launch it will guide you through downloading a Wine runtime (recommended: `Wine 11.4 DXMT (signed)`). Runtime downloads are cached locally, and each bottle builds its own isolated runtime from the selected base runtime.
3. Choose the game executable path and create the bottle; keeping the patch-related defaults is recommended unless you know you need to change them.
4. Launch from the pinned program (or the program list).

A `whisky-yaagl.app.zip` is also attached to each release. `Actions` builds are mainly for preview/testing and may be unstable.

If macOS blocks the app on first launch:

1. Open `System Settings` -> `Privacy & Security`.
2. Find the blocked app message and click `Open Anyway`.

Or, if macOS reports the app is damaged:

```bash
xattr -dr com.apple.quarantine /Applications/whisky-yaagl.app
```

## Compared With YAAGL

This fork draws on YAAGL's game-launch patches and the SteamOS Proton compatibility environment, and follows Whisky's multi-bottle / preconfigurable model rather than YAAGL's patch-on-launch and revert-after-run flow.

- Independent bottles: different games and runtime setups stay fully separated, avoiding cross-contamination.
- Parallel bottles: you can run the same game or different games at the same time without affecting each other.
- More stable day-to-day use: if one bottle breaks, you can delete and rebuild just that bottle without reinstalling the whole app.
- Preconfigured workflow: most options are applied during bottle creation or when toggled in Config, instead of patching and reverting on every launch.
- Fast switching: Wine downloads are cached locally, so switching versions or rebuilding bottles usually does not require downloading Wine again.
- Native macOS app experience: faster launch, smoother interaction, and lower resource usage.

## Data Storage Directory

Data is stored here:

- `~/Library/Application Support/whisky-yaagl/`
  - `Bottles/`
  - `Libraries/`
  - `Downloads/`
- Logs: `~/Library/Logs/whisky-yaagl/`

If older `Whisky` data exists, the app will try to migrate it on first launch.

Note: per-bottle runtime isolation works best on APFS volumes (so the app can use clone/copy-on-write when duplicating bottles).

Recent versions of this fork try to keep one launch session in one log file, so startup troubleshooting is easier.

## Troubleshooting

If a game fails to start, the most useful things to check are:

1. The latest log in `~/Library/Logs/whisky-yaagl/`
2. Whether the game executable path still exists and the drive is still mounted
3. Use HoYoPlay to verify game file integrity

If you cannot solve the problem yourself, please open an issue on [Issues](https://github.com/git8e/whisky-yaagl/issues).

## Credits

This project is built on top of Whisky and the work of the Wine, DXVK, DXMT, MoltenVK, GStreamer, CrossOver, and Apple D3DMetal communities.

Special thanks:

- [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher) for many workflow ideas and reference behavior.
- [Whisky](https://github.com/Whisky-App/Whisky) for the base app and the macOS Wine bottle experience.

The project also relies on or references these open-source projects:

- **Wine compatibility and runtime builds:** [Wine](https://www.winehq.org/), [DXVK](https://github.com/doitsujin/dxvk), [DXMT](https://github.com/3Shain/dxmt), [WineCX](https://github.com/3Shain/winecx), [MoltenVK](https://github.com/KhronosGroup/MoltenVK), and [Gcenx macOS Wine builds](https://github.com/Gcenx/macOS_Wine_builds).
- **Media and game tooling:** [GStreamer](https://gstreamer.freedesktop.org/), [Jadeite](https://codeberg.org/mkrsym1/jadeite), [ReShade](https://github.com/crosire/reshade), [Winetricks](https://github.com/Winetricks/winetricks), and [cabextract](https://www.cabextract.org.uk/).
- **macOS app libraries:** [Sparkle](https://github.com/sparkle-project/Sparkle), [SemanticVersion](https://github.com/SwiftPackageIndex/SemanticVersion), [Swift Argument Parser](https://github.com/apple/swift-argument-parser), [SwiftyTextTable](https://github.com/scottrhoyt/SwiftyTextTable), and [Progress.swift](https://github.com/jkandzi/Progress.swift).
- **Icons:** [Simple Icons](https://simpleicons.org/) for the monochrome Steam glyph.
- **Development tools:** [SwiftLint](https://github.com/realm/SwiftLint).

We also thank [Dawn Winery](https://github.com/dawn-winery/dawn-signed) for the signed Wine/DXMT runtime builds used by the recommended runtime.

Please also support the upstream projects that make this fork possible.
