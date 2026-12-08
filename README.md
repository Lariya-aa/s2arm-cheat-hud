# S2ArmCheatHUD

An in-game cheat panel for [S2Arm](https://github.com/jhaizhou-ops/S2Arm) on macOS. It floats over the fullscreen game without taking focus, opens from the controller, and switches cheats while you play.

English · [简体中文](README.zh-CN.md) · [日本語](README.ja.md)

## Download

Download the macOS arm64 ZIP from the [latest GitHub release](https://github.com/Lariya-aa/s2arm-cheat-hud/releases/latest), unzip it, and open `S2ArmCheatHUD.app`. The HUD requires an Apple Silicon Mac running macOS 14 or later and an existing S2Arm game library. English and Japanese are available starting with v1.1.0.

## What it does

- **Stays out of the game's way.** The panel is a non-activating `NSPanel` that sits above fullscreen games. Clicking it does not take focus from the game, so the game neither pauses nor leaves fullscreen.
- **Opens three ways.** Hold `L3 + R3` on the controller, press `⌥Z`, or use the menu bar item. No Accessibility permission is needed.
- **Works per game.** It lists every game in your S2Arm library and shows the cheat files in the selected game's `cheats/` folder. When you start a game, the panel switches to it. If you then pick another game by hand, your choice stays until a game is started again. When the app starts and no game is running, it opens on the game you played last.
- **Persistent switches.** Turning a cheat on or off takes effect in the running game about a second later.
- **One-shot writes.** Write a value once, then disconnect, instead of leaving a cheat switched on that overwrites the value all the time.
- **Shows what can actually work.** Cheats that patch game code only work if S2Arm built them into the game package. The panel marks the ones that were not and disables their switches. Alternatives of the same cheat (x2 / x5 / x10) are grouped so that only one is on.
- **Does not modify S2Arm.** It only reads and writes files in the game's `cheats/` folder.

## How it talks to S2Arm

S2Arm's cheat thread checks `<library>/games/<game>/cheats/*.txt` about once a second, runs the enabled entries 12 times a second, and reports each entry's state. The HUD uses the same files:

| File | Written by | Content |
| :--- | :--- | :--- |
| `*.txt` | you, or S2Arm's cheat library download | Cheats in Atmosphere format |
| `enabled.txt` | the HUD, the S2Arm launcher | One `file name/entry name` per line; anything not listed is off |
| `status.txt` | S2Arm | `file name/entry name<TAB>status` for every entry |
| `sources.json` | the S2Arm launcher | Records each file's source, such as a public library or a manual import |
| `_oneshot.txt` | the HUD | A temporary one-entry file used for one-shot writes |

The standalone HUD, the launcher, and the built-in panel share `.enabled.lock` when saving switches. While open, the HUD shows switch changes from the launcher even before the game writes `status.txt`.

The HUD reads `BID=…` from the first line of a cheat file and falls back to names such as `BUILDID.txt` or `BUILDID.source.txt`. It compares the first 16 digits without regard to case. It hides public-library files for another build. Manual imports and files without a source record stay visible as `Build mismatch`. Existing switches for those entries can still be turned off.

A one-shot write goes like this:

1. The HUD writes `_oneshot.txt` and adds its entry to `enabled.txt`.
2. It waits until `status.txt` shows that S2Arm loaded and ran the entry.
3. It deletes `_oneshot.txt` and removes the entry from `enabled.txt`.

If S2Arm does not answer within about two seconds, the HUD deletes the temporary file and says so. A success message means S2Arm executed the write. It cannot tell you whether the cheat's address was right for your game.

## Which cheats work

| Kind of cheat | Under S2Arm | In the panel |
| :--- | :--- | :--- |
| Writes data, usually through a pointer chain | Works while the game runs | Switch, plus `⚡ One-shot` |
| Runs only while a button is held | Works while the game runs | Switch only |
| Patches game code (hooks, code caves) | Works only if S2Arm compiled it into the game package | `Compiled in`, or `Code patch · Not compiled in` with the switch disabled |

S2Arm cannot change code pages while a game runs. Its packer compiles code cheats into the package when it builds the game. It only accepts entries that consist entirely of plain writes to fixed addresses in the game's main module. One condition, pointer step or button check in an entry is enough to keep the whole entry out. Many community cheat files are written that way, so their code cheats do nothing.

`tools/normalize_cheats.py` rewrites such files into a form the packer accepts, without changing any instruction or address:

```bash
python3 tools/normalize_cheats.py "<library>/games/<game>"            # every cheat file of that game
python3 tools/normalize_cheats.py "<library>/games/<game>" NAME.txt   # only this file
```

It writes `NAME-s2arm.txt` next to each file it had to rewrite and leaves the original untouched. Rebuild the game in S2Arm afterwards. The panel then shows the rewritten file instead of the original.

Two things to know:

- A cheat that comes in several strengths (x2 / x5 / x10) usually keeps the strength as a value next to its injected code. S2Arm then compiles only the first strength in the file. Move the one you want to the top of its group before rebuilding.
- Files by two different authors usually place their code in the same free space, so only one of them can be compiled in. Rewrite only the file you want.

## Status labels

Each row shows a status based on its switch, build compatibility, and `status.txt`. S2Arm writes the file while a game is running. Between sessions, the file retains the last reported statuses.

| Label | Meaning |
| :--- | :--- |
| `Off` | Off. |
| `Pending…` | The switch changed and S2Arm has yet to report the new state. |
| `Active` | On. S2Arm runs it 12 times a second. |
| `Active (compiled in)` | On, and compiled into the game package. |
| `Address not ready` | The address is not available yet, for example before a save is loaded. S2Arm keeps trying. |
| `Game not loaded` | The game has not finished loading. S2Arm keeps trying. |
| `Unsupported code patch` / `Code patch not compiled in` | The entry tried to change game code while the game was running. S2Arm turned it off. |
| `Build mismatch` | The cheat file is for a different build of the game. |
| `Invalid instruction` | S2Arm could not read the entry. |
| `Execution error` | The entry failed while running. S2Arm turned it off. |

## Controls

| Action | Controller | Keyboard / mouse |
| :--- | :--- | :--- |
| Open or close the panel | Hold `L3 + R3` or `Share (−) + R3` for a moment | `⌥Z`, or the menu bar item |
| Move the selection | D-pad `↑` `↓` | Not needed: click a row's buttons directly |
| Change the rupee amount (rupee card selected) | D-pad `←` `→` (±10), `L1` / `R1` (presets) | Buttons on the card |
| Confirm: fire a one-shot or flip a switch | Bottom face button (`×` on DualSense, `B` on Switch) | Click the row's button |
| Close the panel | Right face button (`○` on DualSense, `A` on Switch) | The `✕` button |
| Switch to another game | — | The pop-up menu at the top of the panel, shown when the library has more than one game. `▶` marks the running game |

The game still receives controller input while the panel is open. Pause the game first if you navigate with the D-pad.

## Built-in quick actions

One game has dedicated one-shot buttons: *The Legend of Zelda: Ocarina of Time* (title ID `0400486024DEC000`, build ID `E0F3CCFAF50065AE`).

- **Rupees:** presets `99` / `200` / `500` / `9999`, or any amount in steps of 10 and 50. The value is set, not added.
- **Refills:** Deku Sticks, Deku Nuts, Deku Seeds, Bombs, Arrows, Bombchus, Magic Beans.

Rupees, sticks, nuts and seeds are confirmed in game. Bombs, arrows, bombchus and beans use offsets found the same way but are untested.

Each of these counters is a `0x28`-byte record in the game's GameData integer table. The HUD writes the value at `+0x1C` and its shadow copy at `+0x20`. Record positions come from the game's `GameDataList`, so the offsets are valid for this build only.

For every other game, the cheat list and its switches work as described above. Only these quick actions are specific to one title.

## Build and run

Requirements:

- An Apple Silicon Mac with macOS 14 or later
- Xcode Command Line Tools (`xcode-select --install`)
- S2Arm with at least one installed game
- Python 3, only for `tools/normalize_cheats.py`

```bash
git clone https://github.com/Lariya-aa/s2arm-cheat-hud.git
cd s2arm-cheat-hud
./build.sh
open dist/S2ArmCheatHUD.app
```

The app has no Dock icon. It lives in the menu bar as a game-controller icon labelled `Cheats`, and the panel opens once at launch. macOS may ask once for Bluetooth access, which wireless controllers need.

Choose **Language** in the menu bar to switch between English, Simplified Chinese, and Japanese. The change takes effect immediately and is remembered. **System Default** follows your macOS language preferences, with Simplified Chinese as the fallback. Game titles and cheat names from the library are shown as supplied.

The HUD reads the library location from S2Arm's own settings, so there is normally nothing to set up. If the panel says it cannot find the library (`S2Arm library folder not found`), open the menu bar item, choose `Change S2Arm Library Folder…`, and pick the S2Arm folder that contains `games/`. The choice is remembered. You can also set the path for one run:

```bash
open -n --env 'S2ARM_LIBRARY=/path/to/S2Arm' dist/S2ArmCheatHUD.app
```

With Xcode installed, run `swift test` from the project root. The tests use temporary game libraries to check build filtering, status synchronization, switch locking, and one-shot cleanup.

## Limitations

- Quick actions exist for one game only.
- Cheats can damage save data. Back up your saves before you try a new one.

## Credits

- [S2Arm](https://github.com/jhaizhou-ops/S2Arm) runs the games and executes the cheats. The HUD only drives its cheat files.
- [Atmosphere](https://github.com/Atmosphere-NX/Atmosphere) defines the [cheat format](https://github.com/Atmosphere-NX/Atmosphere/blob/master/docs/features/cheats.md) these files use.
- CWCheat and TempAR on PSP, [VitaCheat](https://github.com/r0ah/vitacheat) on PS Vita, and [EdiZon](https://github.com/WerWolv/EdiZon) with [Tesla-Menu](https://github.com/WerWolv/Tesla-Menu) on Switch are the in-game cheat menus this panel is modelled on.
- [S2Arm PR #134](https://github.com/jhaizhou-ops/S2Arm/pull/134) by [@neexuan](https://github.com/neexuan) brings a MeloNX-style virtual pad and in-game gear menu to S2Arm on iOS. This project is the same idea for the Mac.

## License

[Apache License 2.0](LICENSE), the same license as S2Arm. [NOTICE](NOTICE) lists the projects this one works with or was modelled on.
