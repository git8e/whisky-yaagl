# Whisky-yaagl for macOS

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [日本語](README.ja.md)

这是一个非官方、由个人独立维护的 Whisky 后续版本，用于在 macOS 上运行 Windows 游戏与应用程序。

## 应用简介

本项目是 [Whisky](https://github.com/Whisky-App/Whisky) 的非官方个人后续维护版本。上游 Whisky 已宣布停止维护（见 [Whisky 维护声明](https://docs.getwhisky.app/maintenance-notice)）。本分支独立继续维护，重点放在更新的 Wine/DXMT 运行时、更可靠的配置流程，以及更频繁的兼容性与易用性更新。

与原版 Whisky 相比，本分支提供更新的运行时和更多功能，并且不限于 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-zh-hans-dark.svg"><img src="images/game-1-zh-hans.svg" width="52" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-zh-hans-dark.svg"><img src="images/game-2-zh-hans.svg" width="127" height="24" align="top"></picture> 或 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-zh-hans-dark.svg"><img src="images/game-3-zh-hans.svg" width="68" height="24" align="top"></picture>，也可用于一般 Windows 游戏与应用程序。它参考了 [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher) 的 Wine 环境配置与补丁方案，使用逻辑更接近于 CrossOver，能帮助你更轻松地完成游戏配置、启动与日常管理。

本项目由个人独立维护，与原版 Whisky 和 YAAGL 项目没有官方关联，也不代表上游项目的立场。

## 截图

<p align="center">
  <img src="images/wine-runtimes.png" alt="Wine 运行时安装" width="420" />
  <img src="images/create-bottle.png" alt="创建容器" width="340" />
</p>

### 主界面

<img src="images/main.png" alt="主界面" width="720" />

## 项目状态

本项目仍在积极维护，**2026 年 12 月**确认可用。

| | |
|---|---|
| 构建 | ![](https://img.shields.io/github/actions/workflow/status/git8e/whisky-yaagl/build.yml) |
| 最新版本 | ![](https://img.shields.io/github/v/release/git8e/whisky-yaagl) |
| 最近提交 | ![](https://img.shields.io/github/last-commit/git8e/whisky-yaagl) |
| 许可证 | ![](https://img.shields.io/github/license/git8e/whisky-yaagl) |

## 主要功能

- 支持 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-zh-hans-dark.svg"><img src="images/game-1-zh-hans.svg" width="52" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-zh-hans-dark.svg"><img src="images/game-2-zh-hans.svg" width="127" height="24" align="top"></picture> 和 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-zh-hans-dark.svg"><img src="images/game-3-zh-hans.svg" width="68" height="24" align="top"></picture>，也可运行一般 Windows 游戏与应用程序；每个容器使用独立 Wine 环境。
- 创建容器时可选择多个 Wine 版本，并支持 Wine 11.x DXMT 运行时（带远程 manifest 与 SHA256 校验）。
- 支持原版 YAAGL 的部分补丁、快速安装 HoYoPlay、游戏自动识别，以及自动接管启动。
- **一键安装 Steam**：主界面新增 Steam 图标安装入口，自动下载官方安装器并以静默方式安装到当前容器；检测到 Steam 后会自动置顶。
- 支持按容器隔离的按键宏，可绑定鼠标侧键触发。
- 支持按容器配置 GStreamer 媒体，改善游戏内视频与音频播放。
- 支持同时运行多个容器/游戏、单独代理设置和 APFS clone 快速复制。
- **<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-zh-hans-dark.svg"><img src="images/game-1-zh-hans.svg" width="52" height="24" align="top"></picture> 解锁帧率（预览）**：需要推荐的 Vintner r12 运行时，仅支持对应的国际服/国服客户端。可从 `30 / 60 / 90 / 120 / 144 / 165 / 240` 中选择，也可直接输入 `30–240` 的自定义值；可选的背景降帧会在客户端失去焦点时降到 10 FPS。帧率处理由游戏进程内模块执行，旧版 Wine 运行时不再提供帧率解锁。

## 系统要求

- Apple Silicon Mac
- macOS 15 或更高版本

## 是否安全

请自行承担使用风险。

## 快速上手

1. 从仓库的 `Releases` 下载最新的 `whisky-yaagl-<version>.dmg`，打开后把 **whisky-yaagl** 拖到 **Applications**，然后推出 DMG。
2. 从“应用程序”启动；首次启动会引导下载 Wine 运行时，推荐 `Wine 11.0 DXMT (YAAGL 签名版)`。运行时下载会缓存到本地，每个容器会基于所选运行时生成独立环境。各运行时的来源与配对规则见 [docs/WINE-CHAIN.md](docs/WINE-CHAIN.md)。
3. 选择游戏可执行文件路径并创建容器；补丁配置建议先保持默认，不确定时不要随意改动。
4. 从置顶的程序（或程序列表）启动。

每个 Release 也会附带 `whisky-yaagl.app.zip`；`Actions` 构建主要用于尝鲜和测试，可能不稳定。

如果首次打开被系统拦截：

1. 打开“系统设置” -> “隐私与安全性”
2. 找到拦截提示，点击“仍要打开”

如果系统提示应用已损坏：

```bash
xattr -dr com.apple.quarantine /Applications/whisky-yaagl.app
```

## 对比 YAAGL

本分支参考了 YAAGL 的游戏启动补丁，以及 SteamOS Proton 的模拟环境，并按 Whisky 的“多容器 / 可预先配置”使用方式来设计，而不是 YAAGL 更偏“启动时 patch / 运行后 revert”的流程。

- 多容器独立：不同游戏和运行环境可以完全分开，避免互相污染。
- 多容器并行：可同时启动同一款或不同游戏，互不影响。
- 运行更加稳定：如果某个容器损坏，可以直接单独删除重建，无需反复重装应用。
- 可预先配置：大多数选项在创建容器或配置页切换时完成，而不是每次启动时再 patch / revert。
- 可快速切换：Wine 安装包下载后会缓存到本地，切换版本或重建容器时通常不需要重新下载 Wine。
- 原生 macOS App 体验：启动更快，操作更流畅，资源占用更少。

## 数据存储目录

数据存放在：

- `~/Library/Application Support/whisky-yaagl/`
  - `Bottles/`
  - `Libraries/`
  - `Downloads/`
- 日志：`~/Library/Logs/whisky-yaagl/`

如果检测到旧版 `Whisky` 数据，会尽量在首次启动时自动迁移。

注意：按容器隔离运行时在 APFS 卷上效果最好（复制容器时可以使用 clone/copy-on-write）。

当前版本会尽量把一次启动过程写进同一个日志文件，方便排查问题。

## 问题排查

1. `~/Library/Logs/whisky-yaagl/` 下最新日志
2. 游戏 exe 路径是否仍然存在，磁盘是否仍然挂载
3. 使用 HoYoPlay 检查游戏资源完整性

如果自己无法解决，请到 [Issues](https://github.com/git8e/whisky-yaagl/issues) 提交 issue。

## 致谢

这个项目建立在 Whisky 以及 Wine、DXVK、DXMT、MoltenVK、GStreamer、CrossOver、Apple D3DMetal 等项目之上。

特别感谢：

- [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher)：提供了很多流程参考实现与思路。
- [Whisky](https://github.com/Whisky-App/Whisky)：提供了本分支的基础框架与 macOS 上的 Wine bottle 体验。

项目还依赖或参考了以下开源项目：

- **Wine 兼容层与运行时构建：** [Wine](https://www.winehq.org/)、[DXVK](https://github.com/doitsujin/dxvk)、[DXMT](https://github.com/3Shain/dxmt)、[WineCX](https://github.com/3Shain/winecx)、[MoltenVK](https://github.com/KhronosGroup/MoltenVK)、[Gcenx macOS Wine builds](https://github.com/Gcenx/macOS_Wine_builds)。
- **媒体与游戏工具：** [GStreamer](https://gstreamer.freedesktop.org/)、[Jadeite](https://codeberg.org/mkrsym1/jadeite)、[ReShade](https://github.com/crosire/reshade)、[Winetricks](https://github.com/Winetricks/winetricks)、[cabextract](https://www.cabextract.org.uk/)。
- **macOS 应用库：** [Sparkle](https://github.com/sparkle-project/Sparkle)、[SemanticVersion](https://github.com/SwiftPackageIndex/SemanticVersion)、[Swift Argument Parser](https://github.com/apple/swift-argument-parser)、[SwiftyTextTable](https://github.com/scottrhoyt/SwiftyTextTable)、[Progress.swift](https://github.com/jkandzi/Progress.swift)。
- **图标素材：** [Simple Icons](https://simpleicons.org/) 提供单色 Steam 图标。
- **开发工具：** [SwiftLint](https://github.com/realm/SwiftLint)。

同时感谢 [Dawn Winery](https://github.com/dawn-winery/dawn-signed) 提供推荐运行时使用的已签名 Wine/DXMT 构建。

也建议支持 Whisky 及上述相关上游项目。
