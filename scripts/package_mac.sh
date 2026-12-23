#!/bin/bash
# 把 build.sh 生成的 云海记事本.app 打成发布用的 zip：
#   云海记事本.app
#   许可证与声明/（MIT 许可证、免责声明）
# 用法：./scripts/package_mac.sh [输出目录]（默认 ../云海记事本-发布/v版本号）
set -euo pipefail
cd "$(dirname "$0")/.."

APP="云海记事本.app"
ZIP_NAME="yunhai-notepad-mac-arm64.zip"

[ -d "$APP" ] || { echo "错误：没有 $APP，请先运行 ./build.sh" >&2; exit 1; }
[ -d "$APP/Contents/Resources/licenses" ] || { echo "错误：$APP 里没有 licenses 文件夹" >&2; exit 1; }
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
OUT_DIR="${1:-../云海记事本-发布/v$VERSION}"

if LC_ALL=C grep -rqa "/Users/" "$APP"; then
    echo "错误：$APP 里含有本机路径 /Users/" >&2
    exit 1
fi
codesign --verify --strict "$APP"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$APP"
mkdir -p "$STAGE/许可证与声明"
cp "$APP/Contents/Resources/licenses/"* "$STAGE/许可证与声明/"

mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/$ZIP_NAME"
# --norsrc：不带扩展属性，解压不会多出 __MACOSX 文件夹
ditto -c -k --norsrc "$STAGE" "$OUT_DIR/$ZIP_NAME"
echo "==> 完成：$OUT_DIR/$ZIP_NAME"
shasum -a 256 "$OUT_DIR/$ZIP_NAME"
