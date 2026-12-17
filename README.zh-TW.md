# Whisky-yaagl for macOS

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [日本語](README.ja.md)

這是一個非官方、由個人獨立維護的 Whisky 後續版本，用於在 macOS 上執行 Windows 遊戲與應用程式。

## 應用程式簡介

本專案是 [Whisky](https://github.com/Whisky-App/Whisky) 的非官方個人後續維護版本。上游 Whisky 已宣布停止維護（見 [Whisky 維護聲明](https://docs.getwhisky.app/maintenance-notice)）。本分支獨立繼續維護，重點放在更新的 Wine/DXMT 執行環境、更可靠的設定流程，以及更頻繁的相容性與易用性更新。

與原版 Whisky 相比，本分支提供更新的執行環境和更多功能，並且不限於 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-zh-hant-dark.svg"><img src="images/game-1-zh-hant.svg" width="52" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-zh-hant-dark.svg"><img src="images/game-2-zh-hant.svg" width="127" height="24" align="top"></picture> 或 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-zh-hant-dark.svg"><img src="images/game-3-zh-hant.svg" width="68" height="24" align="top"></picture>，也可用於一般 Windows 遊戲與應用程式。它參考了 [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher) 的 Wine 環境設定與修補方案，使用邏輯更接近 CrossOver，能幫助你更輕鬆地完成遊戲設定、啟動與日常管理。

本專案由個人獨立維護，與原版 Whisky 和 YAAGL 專案沒有官方關聯，也不代表上游專案的立場。

## 螢幕擷取畫面

<p align="center">
  <img src="images/wine-runtimes.png" alt="Wine 執行環境安裝" width="420" />
  <img src="images/create-bottle.png" alt="建立容器" width="340" />
</p>

### 主畫面

<img src="images/main.png" alt="主畫面" width="720" />

## 專案狀態

本專案仍在積極維護，**2026 年 12 月**確認可用。

| | |
|---|---|
| 建置 | ![](https://img.shields.io/github/actions/workflow/status/git8e/whisky-yaagl/build.yml) |
| 最新版本 | ![](https://img.shields.io/github/v/release/git8e/whisky-yaagl) |
| 最近提交 | ![](https://img.shields.io/github/last-commit/git8e/whisky-yaagl) |
| 授權 | ![](https://img.shields.io/github/license/git8e/whisky-yaagl) |

## 主要功能

- 支援 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-zh-hant-dark.svg"><img src="images/game-1-zh-hant.svg" width="52" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-zh-hant-dark.svg"><img src="images/game-2-zh-hant.svg" width="127" height="24" align="top"></picture> 和 <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-zh-hant-dark.svg"><img src="images/game-3-zh-hant.svg" width="68" height="24" align="top"></picture>，也可執行一般 Windows 遊戲與應用程式；每個容器使用獨立 Wine 環境。
- 建立容器時可選擇多個 Wine 版本，並支援 Wine 11.x DXMT 執行環境（具備遠端 manifest 與 SHA256 驗證）。
- 支援原版 YAAGL 的部分修補、快速安裝 HoYoPlay、遊戲自動辨識，以及自動接管啟動。
- **一鍵安裝 Steam**：主畫面新增 Steam 圖示安裝入口，自動下載官方安裝程式並以靜默方式安裝到目前容器；偵測到 Steam 後會自動置頂。
- 支援依容器隔離的按鍵巨集，可綁定滑鼠側鍵觸發。
- 支援依容器設定 GStreamer 媒體，改善遊戲內影片與音訊播放。
- 支援同時執行多個容器/遊戲、個別代理設定和 APFS clone 快速複製。
- **<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-zh-hant-dark.svg"><img src="images/game-1-zh-hant.svg" width="52" height="24" align="top"></picture> 解鎖幀率（預覽）**：需要推薦的 Vintner r12 執行階段，僅支援對應的國際服/國服客戶端。可從 `30 / 60 / 90 / 120 / 144 / 165 / 240` 中選擇，也可直接輸入 `30–240` 的自訂值；選用的背景降幀會在客戶端失去焦點時降到 10 FPS。幀率處理由遊戲行程內模組執行，舊版 Wine 執行階段不再提供幀率解鎖。

## 系統需求

- Apple Silicon Mac
- macOS 15 或更新版本

## 是否安全

請自行承擔使用風險。

## 快速上手

1. 從倉庫的 `Releases` 下載最新的 `whisky-yaagl-<version>.dmg`，開啟後將 **whisky-yaagl** 拖到 **Applications**，然後退出 DMG。
2. 從「應用程式」啟動；首次啟動會引導下載 Wine 執行環境，建議使用 `Wine 11.4 DXMT (signed)`。執行環境下載後會快取到本機，每個容器會基於所選執行環境建立獨立環境。
3. 選擇遊戲執行檔路徑並建立容器；修補設定建議先保持預設，不確定時不要隨意變更。
4. 從置頂的程式（或程式列表）啟動。

每個 Release 也會附上 `whisky-yaagl.app.zip`；`Actions` 建置主要用於嘗鮮和測試，可能不穩定。

如果首次開啟被系統阻擋：

1. 開啟「系統設定」 -> 「隱私權與安全性」
2. 找到阻擋提示，點選「仍要開啟」

如果系統提示應用程式已損毀：

```bash
xattr -dr com.apple.quarantine /Applications/whisky-yaagl.app
```

## 對比 YAAGL

本分支參考了 YAAGL 的遊戲啟動修補，以及 SteamOS Proton 的模擬環境，並依 Whisky 的「多容器 / 可預先設定」使用方式設計，而不是 YAAGL 更偏向「啟動時 patch / 執行後 revert」的流程。

- 多容器獨立：不同遊戲和執行環境可以完全分開，避免互相污染。
- 多容器並行：可同時啟動同一款或不同遊戲，互不影響。
- 執行更穩定：如果某個容器損壞，可以直接單獨刪除重建，無需反覆重新安裝應用程式。
- 可預先設定：大多數選項在建立容器或設定頁切換時完成，而不是每次啟動時再 patch / revert。
- 可快速切換：Wine 安裝包下載後會快取到本機，切換版本或重建容器時通常不需要重新下載 Wine。
- 原生 macOS App 體驗：啟動更快、操作更流暢、資源佔用更少。

## 資料儲存目錄

資料存放在：

- `~/Library/Application Support/whisky-yaagl/`
  - `Bottles/`
  - `Libraries/`
  - `Downloads/`
- 日誌：`~/Library/Logs/whisky-yaagl/`

如果偵測到舊版 `Whisky` 資料，會盡量在首次啟動時自動移轉。

注意：依容器隔離執行環境在 APFS 卷宗上效果最好（複製容器時可以使用 clone/copy-on-write）。

目前版本會盡量將一次啟動過程寫進同一個日誌檔案，方便排查問題。

## 問題排查

1. `~/Library/Logs/whisky-yaagl/` 下最新日誌
2. 遊戲 exe 路徑是否仍然存在，磁碟是否仍然掛載
3. 使用 HoYoPlay 檢查遊戲資源完整性

如果自己無法解決，請到 [Issues](https://github.com/git8e/whisky-yaagl/issues) 建立 issue。

## 致謝

本專案建立在 Whisky 以及 Wine、DXVK、DXMT、MoltenVK、GStreamer、CrossOver、Apple D3DMetal 等專案之上。

特別感謝：

- [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher)：提供了許多流程參考實作與思路。
- [Whisky](https://github.com/Whisky-App/Whisky)：提供了本分支的基礎框架與 macOS 上的 Wine bottle 體驗。

專案還依賴或參考了以下開源專案：

- **Wine 相容層與執行環境建置：** [Wine](https://www.winehq.org/)、[DXVK](https://github.com/doitsujin/dxvk)、[DXMT](https://github.com/3Shain/dxmt)、[WineCX](https://github.com/3Shain/winecx)、[MoltenVK](https://github.com/KhronosGroup/MoltenVK)、[Gcenx macOS Wine builds](https://github.com/Gcenx/macOS_Wine_builds)。
- **媒體與遊戲工具：** [GStreamer](https://gstreamer.freedesktop.org/)、[Jadeite](https://codeberg.org/mkrsym1/jadeite)、[ReShade](https://github.com/crosire/reshade)、[Winetricks](https://github.com/Winetricks/winetricks)、[cabextract](https://www.cabextract.org.uk/)。
- **macOS 應用程式庫：** [Sparkle](https://github.com/sparkle-project/Sparkle)、[SemanticVersion](https://github.com/SwiftPackageIndex/SemanticVersion)、[Swift Argument Parser](https://github.com/apple/swift-argument-parser)、[SwiftyTextTable](https://github.com/scottrhoyt/SwiftyTextTable)、[Progress.swift](https://github.com/jkandzi/Progress.swift)。
- **圖示素材：** [Simple Icons](https://simpleicons.org/) 提供單色 Steam 圖示。
- **開發工具：** [SwiftLint](https://github.com/realm/SwiftLint)。

同時感謝 [Dawn Winery](https://github.com/dawn-winery/dawn-signed) 提供建議執行環境使用的已簽章 Wine/DXMT 建置。

也建議支持 Whisky 及上述相關上游專案。
