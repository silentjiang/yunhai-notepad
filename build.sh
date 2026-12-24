#!/bin/bash
# 编译并组装 云海记事本.app（只在本机使用，临时签名）
set -euo pipefail
cd "$(dirname "$0")"
APP="云海记事本.app"

swift build -c release --product YunHaiNote
BIN="$(swift build -c release --show-bin-path)/YunHaiNote"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/zh-Hans.lproj"
cp "$BIN" "$APP/Contents/MacOS/YunHaiNote"
# 去掉调试符号：否则里面带着本机的源码路径
strip -S -x "$APP/Contents/MacOS/YunHaiNote"

# 许可证与声明（设置窗口最下面的「开源许可证与声明」会打开这个文件夹）
mkdir -p "$APP/Contents/Resources/licenses"
cp LICENSE licenses/免责声明.txt "$APP/Contents/Resources/licenses/"

TMP="$(mktemp -d)"
ICONSET="$TMP/AppIcon.iconset"
mkdir "$ICONSET"
swift scripts/make_icon.swift "$TMP/icon.png"
for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$TMP"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
    <key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
    <key>CFBundleExecutable</key><string>YunHaiNote</string>
    <key>CFBundleIdentifier</key><string>io.github.yunhai.note</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>云海记事本</string>
    <key>CFBundleDisplayName</key><string>云海记事本</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.1.0</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>文本文件</string>
            <key>CFBundleTypeRole</key><string>Editor</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array><string>public.plain-text</string><string>public.text</string><string>public.log</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "完成：$(pwd)/$APP"
