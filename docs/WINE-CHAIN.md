# 从原版 Wine 到我们实际使用的 Wine

这份文档只讲一条链路：**WineHQ 源码 → macOS 可运行的 Wine → 能跑 DXMT 的 Wine →
分发包 → 启动器注入 → 实际运行的组合**。每一层都注明"输入、做了什么、产出、
怎么验证"，避免再出现 signed 白签、版本对不上、补丁混用。

## 0. 全链路

```
WineHQ wine 11.23（源码）
  │  ① macOS 交叉编译：llvm-mingw 编 PE 端 + Apple clang/SDK 编 unix 端
  ▼
macOS 可运行的 Wine（winemac.drv 负责窗口与 Metal 宿主）
  │  ② 打补丁：行为修正 / 游戏兼容 / DXMT 导出
  ▼
能跑 DXMT 的 Wine（winemac.so 导出 macdrv_functions）
  │  ③ 打包 + 签名：.app / tar.xz、PE Authenticode、Mach-O ad-hoc
  ▼
分发包（Gcenx / yaagl / dawn-signed）
  │  ④ 启动器把 DXMT 写进运行时目录（覆盖同名内置 DLL）
  ▼
实际运行的组合（某版本 Wine + 某版本 DXMT）
```

## 1. 每一步改变了什么

| 步 | 输入 | 做了什么 | 产出 | 验证方法 |
| --- | --- | --- | --- | --- |
| ① | WineHQ 源码 | PE 端用 llvm-mingw 交叉编译；unix 端用 Apple clang + macOS SDK；`--enable-archs=i386,x86_64`；链接 freetype/gnutls/libinotify/libpcap/SDL2/MoltenVK | 能在 macOS 启动的 wine | `wine --version` |
| ② | 上面的 Wine | 打补丁（见第 3 节）；`0014`/`0015` 与 DXMT 有关，`0016`/`0017` 是原生 macOS 集成 | 能加载 DXMT、原生跟随音频/绘制 Dock 图标的 wine | `dyld_info -exports winemac.so \| grep macdrv` |
| ③ | patched Wine | 打 tar.xz；按需做 PE Authenticode / Mach-O ad-hoc 签名 | 分发包 | `codesign -dv`、PE 证书表 |
| ④ | 分发包 + DXMT 包 | 启动器把 DXMT 的 DLL/SO 写进 `lib/wine/x86_64-*` | 实际运行组合 | `DXMT_LOG_PATH` 有日志 |

关键点：**② 和 ③ 是两件事**。补丁决定"能不能跑"，签名决定"游戏认不认"。
我们的默认组合现在是②满足、③退化的（见第 4 节）。

## 2. 版本号为什么看起来乱

同一个东西有五套编号，混着看必然乱：

| 名字 | 含义 | 当前值 |
| --- | --- | --- |
| WineHQ tag | 上游源码版本 | 11.23（2026-12-04） |
| Gcenx recipe | 构建配方版本 | 11.23 |
| riverfog7 recipe | 补丁 fork 的版本 | 11.8（2026-05） |
| 分发包文件名 | 产物名，可能等于或落后 recipe | 11.0 / 11.8 / 11.0-1 |
| DXMT 版本 | 0.80 / 0.81 或 commit（654f547） | 0.81 最新 |

规则：**Wine 版本永远是 WineHQ tag；DXMT 版本永远是 3Shain 的 tag。**
分发包名只是产物标签，不代表它的行为。

## 3. 补丁清单（按来源）

### 3.1 Gcenx 的配方（`Gcenx/macports-wine`，11.23）

只有 1 个补丁：

- `0001-win32u-Enable-host-Vulkan-portability-enumeration.diff`（Vulkan 枚举透传）

### 3.2 riverfog7 的 fork（`riverfog7/macports-wine`，11.8）

21 个 CrossOver HACK（作者 CodeWeavers）+ 22 个 dwproton + 1 个 mf：

| 组 | 数量 | 作用 |
| --- | --- | --- |
| `ntdll` / `wow64cpu` / `kernelbase` / `win32u` | 18 | 线程、加载器、命令行、输入等行为修正 |
| `0006-winemac-CW-HACK-22435.diff` | 1 | **DXMT 导出**（22 KB，含 D3DMetal 附带改动） |
| `0017-winemetal-new-stub.diff` | 1 | 生成 `winemetal.dll` 占位 |
| `2001-msync-CW.patch` | 1 | CrossOver 的 msync 同步实现（85 KB） |
| `dwproton/*` | 22 | ntoskrnl/wdfldr 等内核态 stub，给部分游戏用 |
| `mf/*` | 1 | Media Foundation 读超时 |

另外 `wine-stable` 里有一份**只做 DXMT 导出**的版本：

- `0014-winemac-DXMT-export.diff`（168 行，结构体 80 字节，字段与 DXMT 0.81 完全一致）

Vintner 自己的基础补丁（不再依赖启动器注入 dylib）：

- `0016-winecoreaudio-follow-default-output.diff`：在 `winecoreaudio.drv`
  里监听 macOS 默认输出设备，切换时对正在播放的 shared-mode 输出流执行
  stop / set `CurrentDevice` / start；`0022` 增加轮询兜底。编译进来后始终
  启用，没有开关或环境变量；旧运行时由启动器回退注入 `WhiskyAudioFollow.dylib`。
- `0017-winemac-native-app-icon.diff`：在 `winemac.drv` 原来的
  `create_app_icon_images()` 流程里把 Windows 图标渲染成 macOS squircle；
  设置 `WHISKY_DOCK_BOUNCE=1` 时在图标可用后立刻显示 Dock tile 并请求一次
  attention，`WHISKY_DOCK_CLAIM=<file>` 用 `O_EXCL` 保证多进程启动只有一个
  Dock 图标。`0020` 保持旧启动器 0.9 秒的取消/重请求节奏，只在出现真正可见
  的游戏窗口后停止，并且不强制把窗口切到前台；`0023` 在 `bin/wine` 加载器里
  提前把匹配 `WHISKY_DOCK_GAME` 的游戏进程切换为前台应用，使 Dock tile 在游戏
  进程启动时出现。
- `0018-imm32-ime-caret-position.diff` 把 composition caret 传给 `winemac`；
  `0021-winemac-ime-fallback.diff` 在应用从未报告输入框矩形时，把候选窗口放到
  聚焦窗口底部居中（约 5/6 高度）。

### 3.3 DXMT 侧

DXMT 自己不带 Wine 补丁，只在运行时 `dlsym` 查找：

```c
macdrv_functions = dlsym(RTLD_DEFAULT, "macdrv_functions");
```

拿不到就退化成 `get_win_data` / `release_win_data` /
`macdrv_view_create_metal_view` / `macdrv_view_get_metal_layer` 四个具名符号。
标准 Wine 一个都不导出，所以**必须**由 3.2 里那个补丁提供。

### 3.4 补丁与 11.23 的兼容性（实测）

在 `wine-11.23` 源码上逐个 `patch -p1 --dry-run`：

| 补丁 | 结果 |
| --- | --- |
| `0014-winemac-DXMT-export.diff` | ✅ 干净应用 |
| `0015-winemetal-new-stub.diff` | ✅ 干净应用 |
| `0016-winecoreaudio-follow-default-output.diff` | ✅ 干净应用 |
| `0017-winemac-native-app-icon.diff` | ✅ 干净应用 |
| `0018-imm32-ime-caret-position.diff` | ✅ 干净应用 |
| `0020-winemac-launch-bounce.diff` | ✅ 干净应用 |
| `0021-winemac-ime-fallback.diff` | ✅ 干净应用 |
| `0022-winecoreaudio-default-output-poll.diff` | ✅ 干净应用 |
| `0023-loader-early-dock-tile.diff` | ✅ 干净应用 |
| `0006-winemac-CW-HACK-22435.diff` | ⚠️ 3/4 hunk，`cocoa_window.m` 有 1 个冲突 |
| 其余 20 个 CrossOver 补丁 | 10 个可用，10 个失败（版本相关） |
| 22 个 dwproton + 1 个 mf 补丁 | 未测（与 DXMT 无关） |

结论：**只要 DXMT，不需要 rebase 22 KB 的 0006，直接用 168 行的 0014 即可。**
原生音频跟随和 Dock 图标由 0016/0017 提供；启动器只在旧运行时上回退到
`WhiskyAudioFollow.dylib` 和 `WineLaunchBundle`。

## 4. DXMT 怎么进去的，签名为什么白签

| 文件 | 由谁提供 | 注入位置 |
| --- | --- | --- |
| `d3d10core.dll` / `d3d11.dll` / `dxgi.dll` / `nvngx.dll` | DXMT 包 | `lib/wine/x86_64-windows/`（覆盖内置） |
| `winemetal.dll` | DXMT 包 | `lib/wine/x86_64-windows/` + `system32` |
| `winemetal.so` | DXMT 包 | `lib/wine/x86_64-unix/` |

签名在这一步失效的原因：

1. yaagl 分发包里内置的 `d3d11.dll` / `dxgi.dll` **有** Dawn Winery 的 Authenticode 签名；
2. 但注入会用 DXMT 的 `d3d11.dll` / `dxgi.dll` **覆盖**它们；
3. 而 `654f547` 和官方 `0.81` 的 DXMT 包**没有签名**。

所以只有两个能保住签名的组合：`0.80`（dawn-signed 签名过），或不做注入。

## 5. 混用会怎么坏

| 混法 | 结果 |
| --- | --- |
| Gcenx 11.23 + 任何 DXMT | 黑屏/回退：没有 `macdrv_functions` |
| 11.8 运行时 + `0.81` | 能跑，但 PE 无签名；0.81 未在 11.8 上验证 |
| 11.0 运行时 + `0.80` | 理论上可跑（ABI 一致），但组合未验证 |
| 把 11.23 的 `.so` 和 11.8 的 `.dll` 混放 | 不可行：PE/unix 必须来自同一构建 |

## 6. 目标配置：Wine 11.23 + DXMT 0.81

现状：Vintner 已发布基础产物 `wine-11.23-devel-dxmt-0.81-r12`，由本项目 CI 在
WineHQ 11.23 上构建，DXMT 0.81 已内置，GStreamer framework/插件/scanner 已随
runtime 打包，MoltenVK ICD 使用相对 `library_path`。CI 会验证 `winemac` 导出、
DXMT 文件、自包含性、原生能力标记和 `wine --version`；游戏与反作弊兼容性仍需
按实际程序测试。

r12 包含 r11 的全部原生能力：始终启用的原生音频跟随（0016/0022）、原生 Dock
图标（0017）、单游戏 Dock tile 与启动弹跳（0020/0023）、IME 底部居中回退
（0021），以及每个游戏独立 `.app` bundle 的 `vintner-gamemode` helper（支持
Game Mode、应用名称和图标）。r11 新增由 Windows 程序自身通过 `WM_NCCALCSIZE`
控制标题栏显示/隐藏的 winemac/win32u 补丁（0024）：程序保留 `WS_CAPTION` 并
把客户区扩展到整个窗口时，Cocoa 只隐藏标题栏及其按钮，保留阴影、缩放和非激活
行为，不再需要按应用名检测或 `unframe-hyp` 辅助程序。r12 修正了 0024 的可见
区域计算：Cocoa 窗口框架只跟随程序最终客户区，不再把未覆盖的非客户区边框带入
内容区，因此隐藏标题栏时不会留下左右下约 3px 的白边。HoYoPlay 的标题栏因此由
其自身的 `TitlebarLess` 实现直接控制。清单中 `nativeAudioFollow` /
`nativeDockIcon` / `nativeGameMode` 对 r12 均为 `true`。r11/r10/r9/r8/r7/r6
仍可用；r11 的 0024 会保留约 3px 白边，r9 的旧 Game Mode helper 带有上述链接
缺陷，不建议继续使用；r2/r3 已从下载清单移除。
旧运行时保留启动器的 dylib / beacon 回退路径。输出设备切换、模板图标外观、
多进程单图标、完整启动动画和真全屏 Game Mode 仍需在 Whisky 中按实际程序手动确认。

Gcenx 的 fork 里，我抽查了 5 个 2026-11 之后还有提交的
（`Jason2866`、`amuramatsu`、`wineclover12angrymen`、`NoahBPeterson`、`giodotblue`），
没有一家带 DXMT 导出；`wineclover12angrymen` 和 `NoahBPeterson` 到了 11.22，
但补丁仍然只有 Gcenx 那 1 个。

如果要从上游配方自行复现，步骤固定：

1. 环境：Xcode、MacPorts、llvm-mingw（Gcenx 配方当前用 20261117）。
2. 取 `Gcenx/macports-wine` 的 `emulators/wine-devel`（11.23）。
3. 按 `patches/catalog.json` 和 `scripts/prepare-overlay.sh` 的顺序安装基础
   补丁（`0900`–`0909`），并在 Portfile 的 `patchfiles-append` 中按同样顺序
   加入。

4. `sudo port install wine-devel`（首次会拉源码和依赖，约 1–2 小时）。
5. 验证导出：`dyld_info -exports .../x86_64-unix/winemac.so | grep macdrv`
6. 注入 DXMT 0.81：
   - 包：`dxmt-v0.81.tar.gz`
   - sha256：`476e59eccd974c3dc74510ea8a9d8d923684414ff1a67c3c76d919cc05eccbe3`
   - 结构：`v0.81/{x86_64-windows,x86_64-unix}`

已知风险：

- `0014` 是针对 stable 分支写的；Vintner 已在 11.23 上完成编译验证，自行复现时仍需重跑；
- 0.81 是 unbound（无 Authenticode），如需过反作弊要自己重签；
- 0.81 官方只在 3Shain 自己的 Wine 上验证过；Vintner 已验证可加载，但未覆盖所有游戏。

## 7. 当前清单对应关系

| 清单条目 | 实际是 | DXMT |
| --- | --- | --- |
| `11.0-dxmt-signed-with-patches` | riverfog7 配方 @ 11.0，yaagl 构建 | `654f547`（无签名） |
| `11.8-dxmt-signed-with-patches` | riverfog7 配方 @ 11.8，yaagl 构建 | `654f547` |
| `11.8-dxmt-signed` | riverfog7 配方 @ 11.8，dawn-signed 构建 | `0.80`（有签名） |
| `11.0-1-crossover-signed` | CrossOver 分支，yaagl 构建 | `654f547` |
| `11.23-devel-dxmt-0.81-r12` | Vintner 构建，WineHQ 11.23，程序自身控制标题栏（0024，Cocoa 框架贴合客户区无白边），原生音频/Dock、单游戏 Dock tile/Game Mode，GStreamer + MoltenVK ICD | `0.81`（内置） |
| `11.23-devel-dxmt-0.81-r11` | Vintner 历史构建，WineHQ 11.23，程序自身控制标题栏（0024，隐藏标题栏但保留约 3px 白边），原生音频/Dock、单游戏 Dock tile/Game Mode，GStreamer + MoltenVK ICD | `0.81`（内置） |
| `11.23-devel-dxmt-0.81-r10` | Vintner 历史构建，原生音频/Dock、单游戏 Dock tile/Game Mode（修复嵌套 bundle 链接），GStreamer + MoltenVK ICD | `0.81`（内置） |
| `11.23-devel-dxmt-0.81-r9` | Vintner 历史构建，Game Mode 嵌套 bundle 链接缺陷（以 11 退出） | `0.81`（内置） |
| `11.23-devel-dxmt-0.81-r8` | Vintner 构建，WineHQ 11.23，原生音频/Dock，GStreamer + MoltenVK ICD | `0.81`（内置） |
| `11.23-devel-dxmt-0.81-r7` / `r6` | Vintner 历史构建，原生音频/Dock，GStreamer + MoltenVK ICD | `0.81`（内置） |
| `gcenx-11.23` 等 | Gcenx 原版，无补丁 | 不支持 |

这张表就是"来源不一致"的根源：**同一个 Wine 版本号下，可能对应两种构建、
两种 DXMT、两种签名状态**。看清单时必须同时看 `track`、`dxmtBuild`
和 `-signed` 后缀，不能只看版本号。

## 8. 规则与许可

1. **版本基线**跟 WineHQ tag / Gcenx 配方走；分发包名不作数。
2. **可用性**只看 `winemac.so` 是否导出 `macdrv_functions`，不满足就不注入。
3. **完整性**：每个下载物都用 sha256 固定，包括 DXMT 包。
4. **配对**在清单里显式写 `dxmtBuild`，不允许按版本号猜。
5. **签名**是附加项，不是选型前提；只在需要过反作弊时启用，且 CA 必须由用户
   自己导入容器的信任存储。
6. **许可**：Wine 为 LGPL-2.1+；DXMT 0.80 及之前为 MIT，0.81 起为 LGPL-2.1+。

fork 规则：只 fork **构建配方**（Portfile + 补丁），不 fork Wine 源码。
最小规模就是 Gcenx 的 11.23 Portfile 加上 0900–0903 四个基础补丁。
