# S2ArmCheatHUD

<p align="center">
  <b>macOS 版 S2Arm 向けに設計された軽量かつ非侵入型のゲーム内チートオーバーレイパネル。</b><br>
  PSP の CWCheat / TempAR、PS Vita の VitaCheat、Switch の EdiZon Overlay の操作感を再現。
</p>

<p align="center">
  <a href="README.md">English</a> •
  <a href="README.zh-CN.md">简体中文</a> •
  <a href="README.ja.md">日本語</a>
</p>

---

## 1. プロジェクト概要

**S2ArmCheatHUD** は、macOS 版 **S2Arm**（Apple Silicon 上で動作する Switch ARM64→Metal ネイティブトランスレータ）向けに設計された、軽量かつ非侵入型のゲーム内チートオーバーレイパネルです。

レトロ携帯ゲーム機のチートプラグイン（PSP の `CWCheat` / `TempAR`、PS Vita の `VitaCheat`、Nintendo Switch の `EdiZon Overlay`）の操作感を、macOS 上の S2Arm ゲームプレイで再現します。

* **非アクティブ型オーバーレイ**：ゲーム画面最前面に常時表示され、ゲームのフォーカスを奪いません。
* **デュアル呼び出し**：コントローラーの `L3 + R3` 長押し、またはキーボードショートカット `⌥Z` で瞬時に呼び出し可能。
* **ワンショット注入（パルス注入）**：メモリの常時上書きによるフリーズやセーブデータの破損を防ぎ、ルピーや弾薬などの数値を安全に一度だけ補充。
* **完全非侵入型**：S2Arm の実行ファイルや署名を変更・改ざんすることなく、外部から安全に連携。

---

## 2. 主な機能

* **フォーカスを奪わないフルスクリーンオーバーレイ**
  AppKit の `NSPanel`（`.nonactivatingPanel`）を採用。フルスクリーン表示の Metal ゲーム（`S2ArmGame.app`）の上に自然に浮遊し、クリックしてもゲームが一時停止したりデスクトップが切り替わったりしません。

* **コントローラー＆キーボードによる自在な呼び出し**
  - **コントローラー**：左右のアナログスティック押し込み **`L3 + R3`**、または **`Share(-) + R3`** を約 0.15 秒長押し。
  - **キーボード**：グローバルホットキー **`⌥Z` (`Option + Z`)**（アクセシビリティ権限不要の Carbon API を採用）。
  - **メニューバー常駐**：macOS 上部のメニューバーにある `🎮` アイコンからいつでもアクセス可能。

* **リアルタイム双方向ファイル同期**
  S2Arm のチート管理モジュール（`Cheats.cs`）と直接連携。パネルでチートを切り替えると `cheats/enabled.txt` に即座に反映され、ゲーム再起動なしで効果が適用されます。

* **ワンショット注入（安全な単発書き込み）**
  常時メモリ書き込みによるショップ購入時のフリーズや進行不能を回避するため、書き込み完了後にチート指示を即座に破棄するフィードバックループを実装しています。

* **『ゼルダの伝説 時のオカリナ』専用インジェクター**
  `GameDataMgr` 動的ポインタチェーンを解析し、ルピーの所持上限に応じた段階切り替え（99 / 200 / 500 / 9999）や、デクの棒、デクの実、パチンコの弾、バクダンなどの各種アイテムのワンタッチ補充に対応。

* **競合防止（ミューテックス保護）**
  同じアセンブリフック位置（例：`0x0049DCF0` の無敵化とハート全回復）を共有するチート同士の競合を自動的に検出し、クラッシュを未然に防止します。

---

## 3. 操作方法

> **ヒント**：ゲーム内で `+`（ポーズ）を押してから `L3 + R3` でパネルを呼び出すと、十字キー操作によるキャラクターの誤操作を防ぐことができます。

| 操作内容 | コントローラー | キーボード / マウス |
| :--- | :--- | :--- |
| **パネルの表示 / 非表示** | `L3 + R3` を長押し (~0.15秒) | `⌥Z` (`Option + Z`) |
| **項目の選択** | 十字キー `↑` / `↓` | マウスホバー / クリック |
| **数値微調整 / プリセット** | 十字キー `←` / `→` · `L1` / `R1` | 画面内ボタンをクリック |
| **適用 / スイッチ切り替え** | `×` ボタン（DualSense）/ `B`（Switch） | マウス左クリック |
| **パネルを閉じる** | `○` ボタン（DualSense）/ `A`（Switch） | 閉じるボタン / `Esc` キー |

---

## 4. ビルドと起動

### 動作要件
* macOS Sonoma 14.0 以降（Apple Silicon M1/M2/M3/M4）
* Xcode Command Line Tools（`xcode-select --install`）
* S2Arm が導入されたゲーム環境

### ビルド手順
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

## 参考文献・関連プロジェクト

本プロジェクトは、以下のオープンソースプロジェクト、ハンドヘルド自作コミュニティ、エミュレーション技術の知見に深く敬意を表します：

1. **[S2Arm](https://github.com/jhaizhou-ops/S2Arm)** (`jhaizhou-ops/S2Arm`)
   iOS、iPadOS、macOS 向けネイティブ ARM64 Switch ランタイム。その動的 `Cheats.cs` ファイル監視サービスが、本 HUD の外部連携の基盤となっています。
2. **[Atmosphere](https://github.com/Atmosphere-NX/Atmosphere)** (`Atmosphere-NX/Atmosphere`)
   Nintendo Switch の標準的なカスタムファームウェア。`dmnt:cht` チート仮想マシンのコード仕様は、本ツールのチートパーサーの基盤となっています。
3. **CWCheat & TempAR (PlayStation Portable)**
   PSP カスタムファームウェア（`3.XX` - `6.XX`）時代を代表するゲーム内チートプラグイン。`L + Select` で呼び出すオーバーレイ HUD の設計思想は、本プロジェクトに直接受け継がれています。
4. **[VitaCheat](https://github.com/r0ah/vitacheat)** (`r0ah/vitacheat`, PlayStation Vita)
   PS Vita (`taiHEN`) 向けのリアルタイムメモリ検索およびオーバーレイチートプラグイン。
5. **[EdiZon](https://github.com/WerWolv/EdiZon)** & **[Tesla-Menu](https://github.com/WerWolv/Tesla-Menu)** (Nintendo Switch)
   Nintendo Switch におけるオーバーレイチート管理の金字塔。
6. **MeloNX & [S2Arm PR #134](https://github.com/jhaizhou-ops/S2Arm/pull/134)**
   iOS 向け Switch 仮想ゲームパッドおよびギアメニュー（[@neexuan](https://github.com/neexuan) 氏により S2Arm PR #134 で移植）。そのゲーム内チート切替の着想が、本デスクトップ向け HUD の基盤となりました。

---

## Topics / トピックス

`s2arm` • `macos` • `swift` • `appkit` • `gamecontroller` • `hud-overlay` • `cheat-engine` • `atmosphere-cheats` • `apple-silicon` • `nintendo-switch` • `zelda-ocarina-of-time` • `retro-gaming` • `cwcheat` • `overlay-menu`
