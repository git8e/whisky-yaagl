# Whisky-yaagl for macOS

[English](README.md) | [简体中文](README.zh-CN.md) | [繁體中文](README.zh-TW.md) | [한국어](README.ko.md) | [日本語](README.ja.md)

macOS で Windows のゲームやアプリを実行するための、非公式の Whisky 後継版です。個人が独立して保守しています。

## アプリについて

このプロジェクトは [Whisky](https://github.com/Whisky-App/Whisky) の非公式な個人後継版です。上流の Whisky はメンテナンス終了を発表しています（[Whisky のメンテナンス告知](https://docs.getwhisky.app/maintenance-notice) を参照）。このフォークは独立して保守を続け、新しい Wine/DXMT ランタイム、より確実なセットアップ、より頻繁な互換性・使いやすさの更新に重点を置いています。

オリジナルの Whisky と比べて、このフォークは新しいランタイムと追加機能を提供し、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-ja-dark.svg"><img src="images/game-1-ja.svg" width="52" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-ja-dark.svg"><img src="images/game-2-ja.svg" width="153" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-ja-dark.svg"><img src="images/game-3-ja.svg" width="164" height="24" align="top"></picture> に限定されず、一般的な Windows ゲームやアプリも実行できます。[YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher) の Wine 環境設定とパッチ方式を参考にし、CrossOver に近い使用感で、ゲームの設定、起動、日常的な管理をより簡単に行えます。

このプロジェクトは個人が独立して保守しており、オリジナルの Whisky や YAAGL プロジェクトと公式な関係はなく、上流プロジェクトの立場を代表するものでもありません。

## スクリーンショット

<p align="center">
  <img src="images/wine-runtimes.png" alt="Wine ランタイムのインストール" width="420" />
  <img src="images/create-bottle.png" alt="Bottle の作成" width="340" />
</p>

### メインウィンドウ

<img src="images/main.png" alt="メインウィンドウ" width="720" />

## プロジェクトの状態

このプロジェクトは活発に保守されており、**2026 年 12 月**時点で動作を確認しています。

| | |
|---|---|
| ビルド | ![](https://img.shields.io/github/actions/workflow/status/git8e/whisky-yaagl/build.yml) |
| 最新リリース | ![](https://img.shields.io/github/v/release/git8e/whisky-yaagl) |
| 最終コミット | ![](https://img.shields.io/github/last-commit/git8e/whisky-yaagl) |
| ライセンス | ![](https://img.shields.io/github/license/git8e/whisky-yaagl) |

## 主な機能

- <picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-ja-dark.svg"><img src="images/game-1-ja.svg" width="52" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-2-ja-dark.svg"><img src="images/game-2-ja.svg" width="153" height="24" align="top"></picture>、<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-3-ja-dark.svg"><img src="images/game-3-ja.svg" width="164" height="24" align="top"></picture> を Bottle ごとに分離された Wine ランタイムで実行でき、一般的な Windows ゲームやアプリも実行できます。
- Bottle 作成時に複数の Wine バージョンから選択でき、リモート manifest と SHA256 検証を備えた Wine 11.x DXMT ランタイムを利用できます。
- 上流 YAAGL の一部パッチ、HoYoPlay のクイックインストール、ゲームの自動検出、起動の自動引き継ぎをサポートします。
- **Steam のワンクリックインストール:** メインウィンドウの Steam アイコンから公式インストーラーをダウンロードし、現在の Bottle にサイレントインストールします。Steam が検出されると自動的にピン留めされます。
- Bottle ごとのキーマクロとマウスサイドボタントリガーをサポートします。
- ゲーム内の映像・音声再生を改善する Bottle ごとの GStreamer メディアサポート。
- 複数の Bottle/ゲームの同時実行、個別のプロキシ設定、APFS clone による複製をサポートします。
- **<picture><source media="(prefers-color-scheme: dark)" srcset="images/game-1-ja-dark.svg"><img src="images/game-1-ja.svg" width="52" height="24" align="top"></picture> の FPS 上限解除（プレビュー）:** 推奨の Vintner r12 ランタイムが必要で、対応する OS/CN クライアントのみに対応します。`30 / 60 / 90 / 120 / 144 / 165 / 240` から選択するか、`30`〜`240` の任意の値を入力できます。オプションのバックグラウンドモードでは、クライアントがフォーカスを失うと 10 FPS に下がります。フレームレート処理はゲームプロセス内で実行され、旧版の Wine ランタイムでは FPS 上限解除は提供されません。

## システム要件

- Apple Silicon Mac
- macOS 15 以降

## 安全ですか？

自己責任でご使用ください。

## クイックスタート

1. `Releases` から最新の `whisky-yaagl-<version>.dmg` をダウンロードして開き、**whisky-yaagl** を **Applications** にドラッグしてから DMG を取り出します。
2. `Applications` から起動します。初回起動時に Wine ランタイムのダウンロードを案内します（推奨: `Wine 11.4 DXMT (signed)`）。ランタイムのダウンロードはローカルにキャッシュされ、各 Bottle は選択したベースランタイムから独自の分離ランタイムを作成します。
3. ゲームの実行ファイルのパスを選択して Bottle を作成します。パッチ関連のオプションは、特別な理由がなければデフォルトのままにすることをおすすめします。
4. ピン留めされたプログラム（またはプログラム一覧）から起動します。

各リリースには `whisky-yaagl.app.zip` も添付されます。`Actions` のビルドは主にプレビュー/テスト用で、不安定な場合があります。

macOS が初回起動をブロックする場合:

1. `システム設定` -> `プライバシーとセキュリティ` を開きます。
2. ブロックされたアプリのメッセージを見つけて `このまま開く` をクリックします。

または、macOS がアプリが破損していると表示する場合:

```bash
xattr -dr com.apple.quarantine /Applications/whisky-yaagl.app
```

## YAAGL との比較

このフォークは YAAGL のゲーム起動パッチと SteamOS Proton の互換環境を参考にし、YAAGL の「起動時 patch / 実行後 revert」方式ではなく、Whisky の「複数 Bottle / 事前設定可能」モデルに合わせて設計しています。

- 独立した Bottle: 異なるゲームやランタイム設定が完全に分離され、互いに影響しません。
- 並列 Bottle: 同じゲームや異なるゲームを同時に起動しても、互いに影響しません。
- より安定した日常利用: 1 つの Bottle が壊れても、アプリ全体を再インストールせずにその Bottle だけ削除して作り直せます。
- 事前設定ワークフロー: ほとんどのオプションは Bottle 作成時または設定での切り替え時に適用され、起動のたびにパッチ/復元しません。
- 高速な切り替え: Wine のダウンロードはローカルにキャッシュされるため、バージョン変更や Bottle の再作成時に通常は Wine を再ダウンロードする必要がありません。
- ネイティブ macOS アプリ体験: 高速な起動、滑らかな操作、低いリソース使用量。

## データ保存ディレクトリ

データは次の場所に保存されます:

- `~/Library/Application Support/whisky-yaagl/`
  - `Bottles/`
  - `Libraries/`
  - `Downloads/`
- ログ: `~/Library/Logs/whisky-yaagl/`

古い `Whisky` データがある場合、初回起動時に自動移行を試みます。

注: Bottle ごとのランタイム分離は APFS ボリュームで最適に動作します（Bottle の複製時に clone/copy-on-write を使用できます）。

最近のバージョンでは、起動トラブルを調査しやすくするため、1 回の起動セッションを 1 つのログファイルにまとめるよう努めています。

## トラブルシューティング

ゲームが起動しない場合は、次の点を確認してください:

1. `~/Library/Logs/whisky-yaagl/` の最新ログ
2. ゲームの実行ファイルのパスがまだ存在し、ドライブがマウントされているか
3. HoYoPlay でゲームファイルの整合性を確認する

自分で解決できない場合は、[Issues](https://github.com/git8e/whisky-yaagl/issues) で issue を作成してください。

## クレジット

このプロジェクトは Whisky と、Wine、DXVK、DXMT、MoltenVK、GStreamer、CrossOver、Apple D3DMetal コミュニティの成果の上に成り立っています。

特別な感謝:

- [YAAGL](https://github.com/yaagl/yet-another-anime-game-launcher): ワークフローのアイデアと参考となる動作を提供してくれました。
- [Whisky](https://github.com/Whisky-App/Whisky): ベースアプリと macOS での Wine Bottle 体験を提供してくれました。

このプロジェクトは、次のオープンソースプロジェクトを利用または参考にしています:

- **Wine 互換性とランタイムビルド:** [Wine](https://www.winehq.org/)、[DXVK](https://github.com/doitsujin/dxvk)、[DXMT](https://github.com/3Shain/dxmt)、[WineCX](https://github.com/3Shain/winecx)、[MoltenVK](https://github.com/KhronosGroup/MoltenVK)、[Gcenx macOS Wine builds](https://github.com/Gcenx/macOS_Wine_builds)。
- **メディアとゲームツール:** [GStreamer](https://gstreamer.freedesktop.org/)、[Jadeite](https://codeberg.org/mkrsym1/jadeite)、[ReShade](https://github.com/crosire/reshade)、[Winetricks](https://github.com/Winetricks/winetricks)、[cabextract](https://www.cabextract.org.uk/)。
- **macOS アプリライブラリ:** [Sparkle](https://github.com/sparkle-project/Sparkle)、[SemanticVersion](https://github.com/SwiftPackageIndex/SemanticVersion)、[Swift Argument Parser](https://github.com/apple/swift-argument-parser)、[SwiftyTextTable](https://github.com/scottrhoyt/SwiftyTextTable)、[Progress.swift](https://github.com/jkandzi/Progress.swift)。
- **アイコン:** [Simple Icons](https://simpleicons.org/) のモノクロ Steam グリフ。
- **開発ツール:** [SwiftLint](https://github.com/realm/SwiftLint)。

推奨ランタイムで使用する署名済み Wine/DXMT ビルドを提供してくれている [Dawn Winery](https://github.com/dawn-winery/dawn-signed) にも感謝します。

このフォークを可能にしている上流プロジェクトも支援してください。
