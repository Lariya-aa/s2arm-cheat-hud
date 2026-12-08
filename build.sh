#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="S2ArmCheatHUD"
APP_BUNDLE="${ROOT_DIR}/dist/${APP_NAME}.app"
MACOS_DIR="${APP_BUNDLE}/Contents/MacOS"
RESOURCES_DIR="${APP_BUNDLE}/Contents/Resources"
PLIST_PATH="${APP_BUNDLE}/Contents/Info.plist"

echo "==> 编译 ${APP_NAME}.app (arm64-apple-macosx14.0)..."
mkdir -p "${MACOS_DIR}"

xcrun swiftc \
  -O \
  -swift-version 5 \
  -target arm64-apple-macosx14.0 \
  -framework AppKit \
  -framework SwiftUI \
  -framework GameController \
  -framework Carbon \
  "${ROOT_DIR}"/Sources/S2ArmCheatHUD/*.swift \
  -o "${MACOS_DIR}/${APP_NAME}"

for localization in "${ROOT_DIR}"/Sources/S2ArmCheatHUD/Resources/*.lproj; do
  destination="${RESOURCES_DIR}/${localization##*/}"
  mkdir -p "${destination}"
  install -m 644 "${localization}"/*.strings "${destination}/"
done
install -m 644 "${ROOT_DIR}/LICENSE" "${ROOT_DIR}/NOTICE" "${RESOURCES_DIR}/"

cat > "${PLIST_PATH}" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>S2ArmCheatHUD</string>
    <key>CFBundleIdentifier</key>
    <string>local.s2arm.cheat-hud</string>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh-Hans</string>
    <key>CFBundleName</key>
    <string>S2Arm 金手指面板</string>
    <key>CFBundleDisplayName</key>
    <string>S2Arm 金手指面板</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>监听手柄组合键以在游戏内呼出和操控金手指悬浮面板。</string>
</dict>
</plist>
EOF

codesign --force --sign - "${APP_BUNDLE}"
echo "==> 构建完成：${APP_BUNDLE}"
