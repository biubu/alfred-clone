#!/bin/bash
# Build Alfred Clone into a runnable .app bundle.
#
# The Command Line Tools SDK 27.2 ships macro-based SwiftUI property wrappers
# without the required SwiftUIMacros plugin, so we build against the 26.5 SDK.
set -euo pipefail

cd "$(dirname "$0")/.."

# 版本号唯一来源：打包时写入 Info.plist，应用内通过 Bundle 读取。
VERSION="${APP_VERSION:-1.0.0}"
BUILD_NUMBER="${APP_BUILD:-1}"

SDK="${SDK_PATH:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"

echo "==> 编译 (release)"
# 注意：macOS 自带 bash 3.2 在 set -u 下展开空数组会报 unbound variable，
# 因此这里分成两个显式命令，而不是拼接可能为空的 SDK_ARG 数组。
if [ -d "$SDK" ]; then
    swift build -c release --sdk "$SDK"
else
    echo "未找到 ${SDK}，使用默认 SDK。"
    swift build -c release
fi

APP="dist/AlfredClone.app"
echo "==> 组装 $APP"
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp ".build/release/AlfredClone" "$APP/Contents/MacOS/AlfredClone"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>AlfredClone</string>
    <key>CFBundleDisplayName</key>
    <string>Alfred Clone</string>
    <key>CFBundleExecutable</key>
    <string>AlfredClone</string>
    <key>CFBundleIdentifier</key>
    <string>com.alfredclone.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>Alfred Clone 需要运行 AppleScript 来完成工作流与系统控制命令。</string>
    <key>NSHumanReadableCopyright</key>
    <string>Alfred Clone — SwiftUI replica</string>
</dict>
</plist>
PLIST

echo "==> 生成图标"
ICON_PNG="$(mktemp -d)/icon-1024.png"
swift Scripts/make-icon.swift "$ICON_PNG" >/dev/null
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for spec in "16 icon_16x16.png" "32 icon_16x16@2x.png" "32 icon_32x32.png" "64 icon_32x32@2x.png" \
            "128 icon_128x128.png" "256 icon_128x128@2x.png" "256 icon_256x256.png" "512 icon_256x256@2x.png" \
            "512 icon_512x512.png" "1024 icon_512x512@2x.png"; do
    set -- $spec
    sips -z "$1" "$1" "$ICON_PNG" --out "$ICONSET/$2" >/dev/null 2>&1
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> 临时签名"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo ""
echo "构建完成：$(pwd)/$APP"
echo "启动：open \"$APP\" --args --show"
echo "安装：cp -R \"$APP\" /Applications/"
