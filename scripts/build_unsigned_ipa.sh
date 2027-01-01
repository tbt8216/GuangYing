#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCHEME="GuangYing"
PROJECT="$PROJECT_DIR/GuangYing.xcodeproj"
BUILD_DIR="$PROJECT_DIR/build"
DERIVED_DATA="$BUILD_DIR/DerivedData"
ARCHIVE_PATH="$BUILD_DIR/GuangYing.xcarchive"
PAYLOAD_DIR="$BUILD_DIR/Payload"
IPA_PATH="$BUILD_DIR/GuangYing.ipa"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "错误：未检测到 xcodebuild。请先安装 Xcode（macOS 13.7 请安装 Xcode 15.2），然后运行："
  echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

echo "==> 清理旧的构建产物..."
rm -rf "$BUILD_DIR"
mkdir -p "$PAYLOAD_DIR"

echo "==> 开始编译 Release (未签名 iphoneos)..."
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  DEVELOPMENT_TEAM="" \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  clean build

APP_PATH="$DERIVED_DATA/Build/Products/Release-iphoneos/GuangYing.app"
if [ ! -d "$APP_PATH" ]; then
  echo "错误：未找到编译产物 $APP_PATH"
  exit 1
fi

echo "==> 打包未签名 IPA..."
cp -R "$APP_PATH" "$PAYLOAD_DIR/GuangYing.app"
(
  cd "$BUILD_DIR"
  zip -r -y "$IPA_PATH" Payload
)

echo "==> 完成！未签名 IPA 输出路径："
echo "    $IPA_PATH"
ls -lh "$IPA_PATH"
