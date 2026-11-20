# S2ArmCheatHUD

<p align="center">
  <b>专为 macOS 版 S2Arm 打造的轻量无侵入游戏内悬浮金手指面板。</b><br>
  致敬 PSP CWCheat / TempAR、PSV VitaCheat 与 Switch EdiZon Overlay 的掌机即时金手指体验。
</p>

<p align="center">
  <a href="README.md">English</a> •
  <a href="README.zh-CN.md">简体中文</a> •
  <a href="README.ja.md">日本語</a>
</p>

---

## 1. 项目简介

**S2ArmCheatHUD** 是一款专为 macOS 版 **S2Arm**（运行在 Apple Silicon 上的原生 Switch ARM64-to-Metal 运行层）量身打造的轻量级、无侵入式游戏内悬浮金手指面板。

S2Arm 在 iOS 端提供了便捷的虚拟手柄“齿轮菜单”，而在 macOS 端官方目前仅在桌面启动器中提供出包前的勾选列表，局内仅能通过 `⌘R` 刷新。**S2ArmCheatHUD 完美填补了这一空白**：
* 采用 `.nonactivatingPanel` 悬浮层架构，全屏游戏状态下不夺取窗口焦点、不中断游戏逻辑；
* 支持手柄摇杆双击（`L3 + R3`）与键盘全局快捷键（`⌥Z`）随时呼出与收起；
* 支持常驻功能开关与**单次脉冲式内存注入**（如补满卢比、弹药、道具，写完即止，不持续后台循环覆写）；
* 纯外部协同工作，不注入进程、不反编译、不破坏 S2Arm 官方二进制与签名。

---

## 2. 核心特性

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

## 3. 操作与按键指南

> **使用技巧**：在游戏中建议先按手柄 `+` 键暂停游戏，再按 `L3 + R3` 呼出面板，这样使用十字键选行时林克不会在背景中移动。使用鼠标时则随时可直接点按。

| 操作目标 | 手柄按键 | 键盘 / 鼠标 |
| :--- | :--- | :--- |
| **呼出 / 收起面板** | 长按 `L3 + R3` (约 0.15s) | 按下 `⌥Z` (`Option + Z`) |
| **移动选中项目** | 十字键 `↑` / `↓` | 鼠标悬停 / 点击 |
| **微调数值 / 切换档位** | 十字键 `←` / `→`（微调）· `L1` / `R1`（预设） | 点击界面按钮（`±10` / `预设`） |
| **确认注入 / 切换开关** | `×`（DualSense）/ `B`（Switch） | 鼠标左键点击 |
| **关闭悬浮窗** | `○`（DualSense）/ `A`（Switch） | 点击右上角关闭 / 按 `Esc` |

---

## 4. 编译与运行

### 环境要求
* macOS Sonoma 14.0 或更高版本（Apple Silicon M1/M2/M3/M4 芯片）
* Xcode Command Line Tools（执行 `xcode-select --install` 安装）
* 已安装 S2Arm 并导入了游戏运行环境

### 源码构建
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

## 参考文献与相关项目

本项目在设计与实现过程中深受以下开源项目、掌机自制社区与模拟器工程的启发：

1. **[S2Arm](https://github.com/jhaizhou-ops/S2Arm)** (`jhaizhou-ops/S2Arm`)
   运行在 iOS、iPadOS 与 macOS 上的原生 ARM64 Switch 运行时。其动态 `Cheats.cs` 文件监听服务为本项目的外部无缝协同提供了基础。
2. **[Atmosphere](https://github.com/Atmosphere-NX/Atmosphere)** (`Atmosphere-NX/Atmosphere`)
   Nintendo Switch 事实上的开源定制系统。其 `dmnt:cht` 金手指虚拟机代码规范构成了本工具金手指解析器的语法基石。
3. **CWCheat & TempAR (PlayStation Portable)**
   PSP 自制系统（`3.XX` - `6.XX`）时代开创性的游戏内金手指插件。其通过 `L + Select` 唤起半透明浮层面板的交互范式，直接启发了 S2ArmCheatHUD 的全屏悬浮设计。
4. **[VitaCheat](https://github.com/r0ah/vitacheat)** (`r0ah/vitacheat`, PlayStation Vita)
   PS Vita (`taiHEN`) 平台的实时内存搜索与金手指覆层插件，展示了现代移动设备上硬件加速半透明面板的高效交互。
5. **[EdiZon](https://github.com/WerWolv/EdiZon)** 与 **[Tesla-Menu](https://github.com/WerWolv/Tesla-Menu)** (Nintendo Switch)
   Nintendo Switch 上覆层金手指管理的行业标杆，为底座与掌机模式下的即时内存操作提供了绝佳的设计参考。
6. **MeloNX 与 [S2Arm PR #134](https://github.com/jhaizhou-ops/S2Arm/pull/134)**
   iOS Switch 虚拟手柄与齿轮悬浮菜单交互（由 [@neexuan](https://github.com/neexuan) 在 S2Arm PR #134 中合并移植），其移动端内置金手指切换直接启发了本项目在 macOS 桌面端的悬浮 HUD 方案。

---

## Topics / 标签

`s2arm` • `macos` • `swift` • `appkit` • `gamecontroller` • `hud-overlay` • `cheat-engine` • `atmosphere-cheats` • `apple-silicon` • `nintendo-switch` • `zelda-ocarina-of-time` • `retro-gaming` • `cwcheat` • `overlay-menu`
