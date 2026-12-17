# Whisky-yaagl for macOS

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [日本語](README.ja.md)

macOS에서 Windows 게임과 애플리케이션을 실행하기 위한 비공식 Whisky 후속 버전입니다. 개인이 독립적으로 유지 관리합니다.

## 앱 소개

이 프로젝트는 [Whisky](https://github.com/Whisky-App/Whisky)의 비공식 개인 후속 버전입니다. 원본 Whisky는 유지 관리를 종료한다고 발표했습니다([Whisky 유지 관리 공지](https://docs.getwhisky.app/maintenance-notice) 참고). 이 포크는 독립적으로 계속 유지 관리되며, 더 새로운 Wine/DXMT 런타임, 더 안정적인 설정, 더 빈번한 호환성 및 사용성 업데이트에 중점을 둡니다.

원본 Whisky와 비교할 때 이 포크는 더 새로운 런타임과 더 많은 기능을 제공하며, <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-ko-dark.svg"><img src="images/game-1-ko.svg" width="42" height="24" align="top"></picture>, <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-ko-dark.svg"><img src="images/game-2-ko.svg" width="106" height="24" align="top"></picture>, <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-ko-dark.svg"><img src="images/game-3-ko.svg" width="106" height="24" align="top"></picture>에 국한되지 않고 일반 Windows 게임과 애플리케이션도 실행할 수 있습니다. [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher)의 Wine 환경 설정과 패치 방식을 참고했으며 CrossOver에 더 가까운 사용 흐름으로 게임 설정, 실행, 일상 관리를 더 쉽게 할 수 있습니다.

이 프로젝트는 개인이 독립적으로 유지 관리하며, 원본 Whisky 및 YAAGL 프로젝트와 공식적인 관련이 없고 업스트림 프로젝트의 입장을 대변하지 않습니다.

## 스크린샷

<p align="center">
  <img src="images/wine-runtimes.png" alt="Wine 런타임 설치" width="420" />
  <img src="images/create-bottle.png" alt="Bottle 생성" width="340" />
</p>

### 메인 창

<img src="images/main.png" alt="메인 창" width="720" />

## 프로젝트 상태

이 프로젝트는 활발히 유지 관리되고 있으며 **2026년 12월** 기준으로 정상 작동합니다.

| | |
|---|---|
| 빌드 | ![](https://img.shields.io/github/actions/workflow/status/git8e/whisky-yaagl/build.yml) |
| 최신 릴리스 | ![](https://img.shields.io/github/v/release/git8e/whisky-yaagl) |
| 최근 커밋 | ![](https://img.shields.io/github/last-commit/git8e/whisky-yaagl) |
| 라이선스 | ![](https://img.shields.io/github/license/git8e/whisky-yaagl) |

## 주요 기능

- <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-ko-dark.svg"><img src="images/game-1-ko.svg" width="42" height="24" align="top"></picture>, <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-ko-dark.svg"><img src="images/game-2-ko.svg" width="106" height="24" align="top"></picture>, <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-ko-dark.svg"><img src="images/game-3-ko.svg" width="106" height="24" align="top"></picture>를 Bottle별로 격리된 Wine 런타임에서 실행할 수 있으며, 일반 Windows 게임과 애플리케이션도 실행할 수 있습니다.
- Bottle을 만들 때 여러 Wine 버전 중에서 선택할 수 있고, 원격 manifest와 SHA256 검증을 지원하는 Wine 11.x DXMT 런타임을 사용할 수 있습니다.
- 원본 YAAGL의 일부 패치, HoYoPlay 빠른 설치, 게임 자동 감지, 자동 실행 인계를 지원합니다.
- **Steam 한 번에 설치:** 메인 창의 Steam 아이콘에서 공식 설치 프로그램을 다운로드하고 현재 Bottle에 자동으로 설치합니다. 설치가 감지되면 Steam이 자동으로 고정됩니다.
- Bottle별 키 매크로와 마우스 측면 버튼 트리거를 지원합니다.
- 게임 내 영상과 오디오 재생을 개선하는 Bottle별 GStreamer 미디어 지원.
- 여러 Bottle/게임 동시 실행, 개별 프록시 설정, APFS clone 복제를 지원합니다.
- **<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-ko-dark.svg"><img src="images/game-1-ko.svg" width="42" height="24" align="top"></picture> FPS 잠금 해제(미리보기):** 권장 Vintner r12 런타임이 필요하며 지원 대상 OS/CN 클라이언트에서만 동작합니다. `30 / 60 / 90 / 120 / 144 / 165 / 240` 중에서 선택하거나 `30`~`240` 사이의 사용자 지정 값을 입력할 수 있습니다. 선택적 백그라운드 모드는 클라이언트가 포커스를 잃으면 10 FPS로 낮춥니다. 프레임레이트 작업자는 게임 프로세스 내에서 실행되며, 구버전 Wine 런타임에서는 FPS 잠금 해제가 제공되지 않습니다.

## 시스템 요구 사항

- Apple Silicon Mac
- macOS 15 이상

## 안전한가요?

사용에 따른 위험은 본인이 감수해야 합니다.

## 빠른 시작

1. `Releases`에서 최신 `whisky-yaagl-<version>.dmg`를 다운로드해 열고, **whisky-yaagl**을 **Applications**로 끌어다 놓은 다음 DMG를 꺼냅니다.
2. `Applications`에서 실행합니다. 처음 실행하면 Wine 런타임 다운로드를 안내합니다(권장: `Wine 11.4 DXMT (signed)`). 런타임 다운로드는 로컬에 캐시되며, 각 Bottle은 선택한 기본 런타임에서 자체 격리 런타임을 만듭니다.
3. 게임 실행 파일 경로를 선택한 다음 Bottle을 만듭니다. 패치 관련 옵션은 특별히 변경할 필요가 없다면 기본값을 유지하는 것이 좋습니다.
4. 고정된 프로그램(또는 프로그램 목록)에서 실행합니다.

각 릴리스에는 `whisky-yaagl.app.zip`도 첨부됩니다. `Actions` 빌드는 주로 미리보기/테스트용이며 불안정할 수 있습니다.

macOS가 처음 실행을 차단하는 경우:

1. `시스템 설정` -> `개인정보 보호 및 보안`을 엽니다.
2. 차단된 앱 메시지를 찾아 `그래도 열기`를 클릭합니다.

또는 macOS가 앱이 손상되었다고 표시하는 경우:

```bash
xattr -dr com.apple.quarantine /Applications/whisky-yaagl.app
```

## YAAGL과 비교

이 포크는 YAAGL의 게임 실행 패치와 SteamOS Proton 호환 환경을 참고하여, YAAGL의 '실행 시 patch / 실행 후 revert' 방식 대신 Whisky의 '여러 Bottle / 사전 설정' 모델에 맞게 설계했습니다.

- 독립적인 Bottle: 서로 다른 게임과 런타임 설정이 완전히 분리되어 서로 오염되지 않습니다.
- 병렬 Bottle: 같은 게임이나 서로 다른 게임을 동시에 실행해도 서로 영향을 주지 않습니다.
- 더 안정적인 일상 사용: 하나의 Bottle이 망가져도 앱 전체를 다시 설치하지 않고 해당 Bottle만 삭제하고 다시 만들 수 있습니다.
- 사전 설정 워크플로: 대부분의 옵션은 Bottle을 만들 때 또는 설정에서 전환할 때 적용되며, 매번 실행할 때 패치/되돌리기를 하지 않습니다.
- 빠른 전환: Wine 다운로드가 로컬에 캐시되므로 버전을 바꾸거나 Bottle을 다시 만들 때 보통 Wine을 다시 다운로드하지 않아도 됩니다.
- 네이티브 macOS 앱 경험: 더 빠른 실행, 더 부드러운 상호 작용, 더 낮은 리소스 사용량.

## 데이터 저장 디렉터리

데이터는 다음 위치에 저장됩니다.

- `~/Library/Application Support/whisky-yaagl/`
  - `Bottles/`
  - `Libraries/`
  - `Downloads/`
- 로그: `~/Library/Logs/whisky-yaagl/`

이전 `Whisky` 데이터가 있으면 처음 실행할 때 자동으로 마이그레이션을 시도합니다.

참고: Bottle별 런타임 격리는 APFS 볼륨에서 가장 잘 작동합니다(Bottle을 복제할 때 clone/copy-on-write를 사용할 수 있음).

최근 버전은 시작 문제를 더 쉽게 진단할 수 있도록 한 번의 실행 세션을 하나의 로그 파일에 기록하려고 합니다.

## 문제 해결

게임이 시작되지 않으면 다음을 확인하세요.

1. `~/Library/Logs/whisky-yaagl/`의 최신 로그
2. 게임 실행 파일 경로가 여전히 존재하고 드라이브가 마운트되어 있는지
3. HoYoPlay로 게임 파일 무결성 확인

스스로 해결할 수 없다면 [Issues](https://github.com/git8e/whisky-yaagl/issues)에 issue를 등록해 주세요.

## 크레딧

이 프로젝트는 Whisky와 Wine, DXVK, DXMT, MoltenVK, GStreamer, CrossOver, Apple D3DMetal 커뮤니티의 작업을 기반으로 합니다.

특별 감사:

- [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher): 워크플로 아이디어와 참고 동작을 제공했습니다.
- [Whisky](https://github.com/Whisky-App/Whisky): 기본 앱과 macOS Wine Bottle 경험을 제공했습니다.

이 프로젝트는 다음 오픈 소스 프로젝트를 사용하거나 참고합니다.

- **Wine 호환성 및 런타임 빌드:** [Wine](https://www.winehq.org/), [DXVK](https://github.com/doitsujin/dxvk), [DXMT](https://github.com/3Shain/dxmt), [WineCX](https://github.com/3Shain/winecx), [MoltenVK](https://github.com/KhronosGroup/MoltenVK), [Gcenx macOS Wine builds](https://github.com/Gcenx/macOS_Wine_builds).
- **미디어 및 게임 도구:** [GStreamer](https://gstreamer.freedesktop.org/), [Jadeite](https://codeberg.org/mkrsym1/jadeite), [ReShade](https://github.com/crosire/reshade), [Winetricks](https://github.com/Winetricks/winetricks), [cabextract](https://www.cabextract.org.uk/).
- **macOS 앱 라이브러리:** [Sparkle](https://github.com/sparkle-project/Sparkle), [SemanticVersion](https://github.com/SwiftPackageIndex/SemanticVersion), [Swift Argument Parser](https://github.com/apple/swift-argument-parser), [SwiftyTextTable](https://github.com/scottrhoyt/SwiftyTextTable), [Progress.swift](https://github.com/jkandzi/Progress.swift).
- **아이콘:** [Simple Icons](https://simpleicons.org/)의 단색 Steam 글리프.
- **개발 도구:** [SwiftLint](https://github.com/realm/SwiftLint).

권장 런타임에 사용되는 서명된 Wine/DXMT 빌드를 제공한 [Dawn Winery](https://github.com/dawn-winery/dawn-signed)에도 감사드립니다.

이 포크를 가능하게 하는 업스트림 프로젝트도 지원해 주세요.
