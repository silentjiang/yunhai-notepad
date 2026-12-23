#!/bin/bash
# 编译 iPhone 版并打包成未签名的 ipa（由 SideStore 等工具用安装者自己的 Apple ID 签名）
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
VERSION="1.0.0"
OUT_DIR="../云海记事本-发布/ios-v$VERSION"
IPA_NAME="yunhai-notepad-ios.ipa"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

xcodebuild -project ios/YunHaiNote.xcodeproj -target YunHaiNote -configuration Release -sdk iphoneos \
    SYMROOT="$WORK/build" OBJROOT="$WORK/obj" MARKETING_VERSION="$VERSION" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" -quiet

mkdir "$WORK/Payload"
cp -R "$WORK/build/Release-iphoneos/YunHaiNote.app" "$WORK/Payload/"
BIN="$WORK/Payload/YunHaiNote.app/YunHaiNote"
strip -S -x "$BIN"
if grep -a -q "/Users/" "$BIN"; then echo "错误：程序里含有本机路径" >&2; exit 1; fi
if [ -e "$WORK/Payload/YunHaiNote.app/embedded.mobileprovision" ]; then echo "错误：带有描述文件" >&2; exit 1; fi

mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/$IPA_NAME"
OUT="$(cd "$OUT_DIR" && pwd)/$IPA_NAME"
(cd "$WORK" && zip -qry -X "$OUT" Payload)
echo "完成：$OUT_DIR/$IPA_NAME"
shasum -a 256 "$OUT"
