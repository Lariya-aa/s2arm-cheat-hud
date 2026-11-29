# S2Arm macOS 游戏内金手指面板

补丁对应上游 S2Arm 提交 `6c373171907227c4e2eedc8321fc4d39f9a8acca`。在该版本的独立源码检出中执行以下命令，第二个参数替换为补丁的绝对路径。

```sh
git apply --check /path/to/s2arm-cheat-panel.patch
git apply /path/to/s2arm-cheat-panel.patch
make -j6 host S2A_CS=1 S2A_MAC_FRONTEND=1
```

构建采用上游要求的官方 .NET SDK 和 Xcode 工具链。用新生成的宿主和配套的 `libs2a_vaguard.dylib` 制作独立测试包。游戏运行时，通过「显示 → 金手指」或 ⌥Z 打开面板。方向键或手柄十字键选择条目，确认键切换，取消键关闭。
