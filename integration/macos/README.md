# S2Arm macOS 游戏内金手指面板

补丁对应上游 S2Arm 提交 `6c373171907227c4e2eedc8321fc4d39f9a8acca`。在该版本的独立源码检出中执行以下命令，第二个参数替换为补丁的绝对路径。

```sh
git apply --check /path/to/s2arm-cheat-panel.patch
git apply /path/to/s2arm-cheat-panel.patch
make -j6 host S2A_CS=1 S2A_MAC_FRONTEND=1
```

构建采用上游要求的官方 .NET SDK 和 Xcode 工具链。用新生成的宿主和配套的 `libs2a_vaguard.dylib` 制作独立测试包。游戏运行时，通过「显示 → 金手指」或 ⌥Z 打开面板。方向键或手柄十字键选择条目，确认键切换，取消键关闭。

## 本机 FF 验收

在 Apple Silicon Mac 上，使用微软 .NET SDK 10.0.403（arm64）编译独立宿主 `dist/S2ArmCheatTest.app`。游戏镜像、存档和金手指目录均使用测试副本。

- 在《FINAL FANTASY RESONANCE》游戏窗口按 ⌥Z，观察到面板打开、收起、再次打开。原生输入回归测试覆盖了按住快捷键产生的重复事件。
- 只启用 `Register check`。该条目仅设置金手指解释器的寄存器。面板显示「生效中」，手柄 A 关闭条目后，引擎回读「关」。
- 通过本地 Xbox GIP 中继发送模拟手柄输入。面板打开时左摇杆输入被屏蔽。按 B 收起面板后，游戏 HID 共享内存读出左摇杆 `(23629, 0)`，松开后读出 `(0, 0)`。
- 退出前确认测试目录的 `enabled.txt` 为空、`status.txt` 中测试项为「关」。通过 ⌘Q 退出，独立宿主返回 0。现有安装的宿主可执行文件在测试前后的 SHA-256 一致。
