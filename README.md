# S2ArmCheatHUD

<p align="center">
  <b>A lightweight, non-intrusive in-game cheat overlay panel for S2Arm on macOS.</b><br>
  Inspired by retro handheld in-game cheat menus (PSP CWCheat / TempAR, PS Vita VitaCheat, Switch EdiZon Overlay).
</p>

<p align="center">
  <a href="#english">English</a> •
  <a href="#简体中文">简体中文</a> •
  <a href="#日本語">日本語</a>
</p>

---

<a name="english"></a>
## English

### 1. Overview

**S2ArmCheatHUD** is a standalone, non-activating floating HUD application designed specifically for **S2Arm** (the native Switch ARM64-to-Metal runtime on Apple Silicon macOS). 

While S2Arm provides an in-game gear menu on iOS, on macOS cheats can normally only be toggled via the desktop launcher prior to game launch or refreshed via `⌘R`. **S2ArmCheatHUD** bridges this gap:
* It floats on top of native macOS full-screen games without stealing keyboard or controller focus (`.nonactivatingPanel`).
* It can be summoned instantly during gameplay using gamepad stick clicks (`L3 + R3`) or a global hotkey (`⌥Z`).
* It supports both persistent cheat toggles and **one-shot pulse injection** (e.g. adding rupees, ammo, or items once without infinite background memory loop freezing).
* It remains 100% decoupled from S2Arm binaries—no reverse engineering, process injection, or code signature tampering required.

---

### 2. Key Features

* **Non-Activating Full-Screen Overlay**
  Built with AppKit's `NSPanel` (`.nonactivatingPanel` + `.canJoinAllSpaces` + `.fullScreenAuxiliary`). The HUD floats directly over native fullscreen Metal game windows (`S2ArmGame.app`). Clicking buttons or interacting with the HUD **never steals focus**, preventing game pauses, window minimization, or desktop switching.

* **Dual Invocation (Gamepad & Global Keyboard Shortcut)**
  - **Gamepad**: Hold **`L3 + R3`** (both analog stick clicks) or **`Share(-) + R3`** for ~0.15 seconds (monitored via Apple `GameController` framework).
  - **Keyboard**: Press **`⌥Z` (`Option + Z`)** globally (registered via Carbon `RegisterEventHotKey`, requiring **no** macOS Accessibility permissions).
  - **Menu Bar Status Item**: Persistent `🎮` icon in the macOS status bar for direct mouse access and library path configuration.

* **Live Dynamic File Synchronization**
  Seamlessly interfaces with S2Arm's built-in cheat engine (`Cheats.cs`), which watches `cheats/enabled.txt` and `status.txt` at 1-second intervals. Changes made in the HUD take effect in real time during gameplay.

* **One-Shot Pulse Injection (Zero Background Loop Freezing)**
  Continuous background cheat loops can freeze values, causing wallet overflow, store transaction animation hangs, or save corruption. S2ArmCheatHUD implements closed-loop pulse injection:
  1. Writes a temporary dynamic cheat specification (`_oneshot.txt`).
  2. Polls S2Arm's `status.txt` until it reports `Applied` (`生效中`).
  3. Immediately deletes the temporary cheat file upon confirmation.
  4. Keeps memory free from perpetual writes.

* **Zelda: Ocarina of Time Injector**
  Includes specialized support for *The Legend of Zelda: Ocarina of Time* (`0400486024DEC000` / `BID=E0F3CCFAF50065AE`):
  - **`GameDataMgr` Pointer Chain**: Double-buffer writes (`+0x1C` current & `+0x20` max capacity) for Rupees with preset wallet tiers (`99`, `200`, `500`, `9999`) and fine-tuning (`±10`, `±50`).
  - **Item Refills**: One-shot replenishment for Deku Sticks, Deku Nuts, Slingshot Seeds, Bombs, Arrows, Bombchus, and Magic Beans.

* **Conflict Detection & Mutex Protection**
  Parses Atmosphere `.txt` hook addresses. When two cheats share the same `.text` modification point (e.g., `No damage` and `Refill hearts` at `0x0049DCF0`), toggling one automatically deactivates the conflicting entry to prevent crashes.

---

### 3. Controls & Navigation

> **Tip**: In-game, press `+` to pause game logic before pressing `L3 + R3` to open the HUD. This ensures D-Pad navigation does not move your in-game character.

| Action | Gamepad | Keyboard / Mouse |
| :--- | :--- | :--- |
| **Summon / Dismiss HUD** | Hold `L3 + R3` (~0.15s) | Press `⌥Z` (`Option + Z`) |
| **Navigate Items** | D-Pad `↑` / `↓` | Mouse Hover / Click |
| **Adjust Value / Preset** | D-Pad `←` / `→` (Fine) · `L1` / `R1` (Tiers) | UI Buttons (`-10`, `+50`, etc.) |
| **Confirm / Toggle** | `Cross (×)` (DualSense) / `B` (Switch) | Mouse Left Click |
| **Close HUD** | `Circle (○)` (DualSense) / `A` (Switch) | Close Button / `Escape` |

---

### 4. Build & Installation

#### Requirements
* macOS Sonoma 14.0 or later (Apple Silicon M1/M2/M3/M4)
* Xcode Command Line Tools (`xcode-select --install`)
* S2Arm installed with a prepared game library

#### Build from Source
```bash
# Clone the repository
git clone https://github.com/your-username/s2arm-cheat-hud.git
cd s2arm-cheat-hud

# Build standalone Application Bundle
chmod +x build.sh
./build.sh

# Launch the app
open dist/S2ArmCheatHUD.app
```

---

<a name="简体中文"></a>
## 简体中文

### 1. 项目简介

**S2ArmCheatHUD** 是一款专为 macOS 版 **S2Arm**（运行在 Apple Silicon 上的原生 Switch ARM64-to-Metal 运行层）量身打造的轻量级、无侵入式游戏内悬浮金手指面板。

S2Arm 在 iOS 端提供了便捷的虚拟手柄“齿轮菜单”，而在 macOS 端官方目前仅在桌面启动器中提供出包前的勾选列表，局内仅能通过 `⌘R` 刷新。**S2ArmCheatHUD 完美填补了这一空白**：
* 采用 `.nonactivatingPanel` 悬浮层架构，全屏游戏状态下不夺取窗口焦点、不中断游戏逻辑；
* 支持手柄摇杆双击（`L3 + R3`）与键盘全局快捷键（`⌥Z`）随时呼出与收起；
* 支持常驻功能开关与**单次脉冲式内存注入**（如补满卢比、弹药、道具，写完即止，不持续后台循环覆写）；
* 纯外部协同工作，不注入进程、不反编译、不破坏 S2Arm 官方二进制与签名。

---

### 2. 核心特性

* **全屏置顶且不抢占焦点**
  基于 AppKit `NSPanel`（`.nonactivatingPanel` + `.canJoinAllSpaces` + `.fullScreenAuxiliary`）构建。悬浮面板直接呈现在全屏游戏画面最上方，鼠标点击面板**不会夺走 `S2ArmGame.app` 的键盘与手柄焦点**，避免任何失焦暂停或全屏切屏。

* **手柄与键盘全局热键双呼出**
  - **手柄呼出/收起**：同时按下左右摇杆 **`L3 + R3`** 或 **`Share(-) + R3`** 约 0.15 秒（基于系统 `GameController` 框架边缘检测）。
  - **键盘呼出/收起**：全局快捷键 **`⌥Z` (`Option + Z`)**（基于 Carbon `RegisterEventHotKey`，**无需授予任何辅助功能隐私权限**）。
  - **状态栏常驻**：顶部菜单栏常驻 `🎮` 图标，支持一键呼出、切换游戏目录与退出。

* **内核级动态文件热重载**
  直接对接 S2Arm 内部每秒轮询一次的 `Cheats.cs` 文件监听服务。面板修改 `cheats/enabled.txt` 后，S2Arm 局内立即重载生效，无需重启游戏。

* **单次脉冲式注入（防死循环覆写）**
  避免传统金手指每秒 60 次持续锁死内存导致的商店扣费卡死、存档切换异常或数值回滚：
  1. 生成临时脉冲指令文件 `_oneshot.txt`；
  2. 实时轮询 S2Arm 的 `status.txt` 状态，确认返回 `生效中`；
  3. 确认写入成功后，**立即删除临时文件**，断开内存注入链路。

* **《塞尔达传说：时之笛》动态指针注入器**
  内置针对《塞尔达传说：时之笛》（`0400486024DEC000` / `BID=E0F3CCFAF50065AE`）的指针链解析：
  - **`GameDataMgr` 动态指针**：对齐主副双缓冲（`+0x1C` 当前与 `+0x20` 上限），支持钱包档位（`99`、`200`、`500`、`9999`）与步进调节（`±10`、`±50`）。
  - **消耗品补给**：德库木棍、坚果、弹弓种子、炸弹、弓箭、炸弹鼠、魔法豆一键补满。

* **代码挂钩冲突互斥保护**
  解析 Atmosphere 格式的汇编修改地址。当两个条目共用相同 hook 点时（例如 `No damage` 与 `Refill hearts` 共用 `0x0049DCF0`），开启其一时自动关闭冲突项，防止汇编覆写冲突引发崩溃。

---

### 3. 操作与按键指南

> **使用技巧**：在游戏中建议先按手柄 `+` 键暂停游戏，再按 `L3 + R3` 呼出面板，这样使用十字键选行时林克不会在背景中移动。使用鼠标时则随时可直接点按。

| 操作目标 | 手柄按键 | 键盘 / 鼠标 |
| :--- | :--- | :--- |
| **呼出 / 收起面板** | 长按 `L3 + R3` (约 0.15s) | 按下 `⌥Z` (`Option + Z`) |
| **移动选中项目** | 十字键 `↑` / `↓` | 鼠标悬停 / 点击 |
| **微调数值 / 切换档位** | 十字键 `←` / `→`（微调）· `L1` / `R1`（预设） | 点击界面按钮（`±10` / `预设`） |
| **确认注入 / 切换开关** | `×`（DualSense）/ `B`（Switch） | 鼠标左键点击 |
| **关闭悬浮窗** | `○`（DualSense）/ `A`（Switch） | 点击右上角关闭 / 按 `Esc` |

---

### 4. 编译与运行

#### 环境要求
* macOS Sonoma 14.0 或更高版本（Apple Silicon M1/M2/M3/M4 芯片）
* Xcode Command Line Tools（执行 `xcode-select --install` 安装）
* 已安装 S2Arm 并导入了游戏运行环境

#### 源码构建
```bash
# 获取源码
git clone https://github.com/your-username/s2arm-cheat-hud.git
cd s2arm-cheat-hud

# 一键打包编译独立 macOS App
chmod +x build.sh
./build.sh

# 启动面板
open dist/S2ArmCheatHUD.app
```

---

<a name="日本語"></a>
## 日本語

### 1. プロジェクト概要

**S2ArmCheatHUD** は、macOS 版 **S2Arm**（Apple Silicon 上で動作する Switch ARM64→Metal ネイティブトランスレータ）向けに設計された、軽量かつ非侵入型のゲーム内チートオーバーレイパネルです。

レトロ携帯ゲーム機のチートプラグイン（PSP の `CWCheat` / `TempAR`、PS Vita の `VitaCheat`、Nintendo Switch の `EdiZon Overlay`）の操作感を、macOS 上の S2Arm ゲームプレイで再現します。

* **非アクティブ型オーバーレイ**：ゲーム画面最前面に常時表示され、ゲームのフォーカスを奪いません。
* **デュアル呼び出し**：コントローラーの `L3 + R3` 長押し、またはキーボードショートカット `⌥Z` で瞬時に呼び出し可能。
* **ワンショット注入（パルス注入）**：メモリの常時上書きによるフリーズやセーブデータの破損を防ぎ、ルピーや弾薬などの数値を安全に一度だけ補充。
* **完全非侵入型**：S2Arm の実行ファイルや署名を変更・改ざんすることなく、外部から安全に連携。

---

### 2. 主な機能

* **フォーカスを奪わないフルスクリーンオーバーレイ**
  AppKit の `NSPanel`（`.nonactivatingPanel`）を採用。フルスクリーン表示の Metal ゲーム（`S2ArmGame.app`）の上に自然に浮遊し、クリックしてもゲームが一時停止したりデスクトップが切り替わったりしません。

* **コントローラー＆キーボードによる自在な呼び出し**
  - **コントローラー**：左右のアナログスティック押し込み **`L3 + R3`**、または **`Share(-) + R3`** を約 0.15 秒長押し。
  - **キーボード**：グローバルホットキー **`⌥Z` (`Option + Z`)**（アクセシビリティ権限不要の Carbon API を採用）。
  - **メニューバー常駐**：macOS 上部のメニューバーにある `🎮` アイコンからいつでもアクセス可能。

* **リアルタイム双方向ファイル同期**
  S2Arm のチート管理モジュール（`Cheats.cs`）と直接連携。パネルでチートを切り替えると `cheats/enabled.txt` に即座に反映され、ゲーム再起動なしで効果が適用されます。

* **ワンショット注入（安全な単発書き込み）**
  常時メモリ書き込みによるショップ購入时的フリーズや進行不能を回避するため、書き込み完了後にチート指示を即座に破棄するフィードバックループを実装しています。

* **『ゼルダの伝説 時のオカリナ』専用インジェクター**
  `GameDataMgr` 動的ポインタチェーンを解析し、ルピーの所持上限に応じた段階切り替え（99 / 200 / 500 / 9999）や、デクの棒、デクの実、パチンコの弾、バクダンなどの各種アイテムのワンタッチ補充に対応。

* **競合防止（ミューテックス保護）**
  同じアセンブリフック位置（例：`0x0049DCF0` の無敵化とハート全回復）を共有するチート同士の競合を自動的に検出し、クラッシュを未然に防止します。

---

### 3. 操作方法

> **ヒント**：ゲーム内で `+`（ポーズ）を押してから `L3 + R3` でパネルを呼び出すと、十字キー操作によるキャラクターの誤操作を防ぐことができます。

| 操作内容 | コントローラー | キーボード / マウス |
| :--- | :--- | :--- |
| **パネルの表示 / 非表示** | `L3 + R3` を長押し (~0.15秒) | `⌥Z` (`Option + Z`) |
| **項目の選択** | 十字キー `↑` / `↓` | マウスホバー / クリック |
| **数値微調整 / プリセット** | 十字キー `←` / `→` · `L1` / `R1` | 画面内ボタンをクリック |
| **適用 / スイッチ切り替え** | `×` ボタン（DualSense）/ `B`（Switch） | マウス左クリック |
| **パネルを閉じる** | `○` ボタン（DualSense）/ `A`（Switch） | 閉じるボタン / `Esc` キー |

---

### 4. ビルドと起動

#### 動作要件
* macOS Sonoma 14.0 以降（Apple Silicon M1/M2/M3/M4）
* Xcode Command Line Tools（`xcode-select --install`）
* S2Arm が導入されたゲーム環境

#### ビルド手順
```bash
# リポジトリのクローン
git clone https://github.com/your-username/s2arm-cheat-hud.git
cd s2arm-cheat-hud

# アプリバンドルの一括ビルド
chmod +x build.sh
./build.sh

# アプリの起動
open dist/S2ArmCheatHUD.app
```

---

<a name="references-and-related-projects"></a>
## References & Related Projects / 参考文献与相关项目 / 参考文献・関連プロジェクト

This project is built with deep gratitude towards the following open-source projects, handheld homebrew communities, and emulation platforms (all URLs verified):

1. **[S2Arm](https://github.com/jhaizhou-ops/S2Arm)** (`jhaizhou-ops/S2Arm`)
   The native ARM64 Switch runtime for iOS, iPadOS, and macOS. S2Arm's core architecture and its dynamic `Cheats.cs` file-watching service provide the foundation for this HUD overlay.

2. **[Atmosphere](https://github.com/Atmosphere-NX/Atmosphere)** (`Atmosphere-NX/Atmosphere`)
   The definitive custom firmware for Nintendo Switch. The `dmnt:cht` cheat virtual machine format and specification used across Atmosphere-compatible cheat files form the syntactic backbone of our parser.

3. **CWCheat & TempAR (PlayStation Portable)**
   The legendary in-game cheat plugins developed for PSP custom firmware (`3.XX` - `6.XX`). They pioneered the non-intrusive overlay HUD paradigm that directly inspired the design of S2ArmCheatHUD.

4. **[VitaCheat](https://github.com/r0ah/vitacheat)** (`r0ah/vitacheat`, PlayStation Vita)
   A real-time memory search and cheat overlay plugin for PS Vita (`taiHEN`), demonstrating the power of hardware-accelerated translucent in-game panels on modern handhelds.

5. **[EdiZon](https://github.com/WerWolv/EdiZon)** & **[Tesla-Menu](https://github.com/WerWolv/Tesla-Menu)** (Nintendo Switch)
   The gold standard for Nintendo Switch overlay cheat management, providing real-time cheat toggles and memory manipulation in handheld and docked modes.

6. **MeloNX & [S2Arm PR #134](https://github.com/jhaizhou-ops/S2Arm/pull/134)**
   The iOS Switch virtual pad and in-game gear menu interaction ported by [@neexuan](https://github.com/neexuan) in S2Arm PR #134, whose mobile in-game cheat toggles directly inspired our desktop macOS HUD overlay solution.

---

<a name="topics"></a>
## Topics / 标签

`s2arm` • `macos` • `swift` • `appkit` • `gamecontroller` • `hud-overlay` • `cheat-engine` • `atmosphere-cheats` • `apple-silicon` • `nintendo-switch` • `zelda-ocarina-of-time` • `retro-gaming` • `cwcheat` • `overlay-menu`
