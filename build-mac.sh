#!/bin/bash
# 在 macOS 上一键构建 ShellXAI.tipa（需要有 Xcode，命令行工具即可）
set -euo pipefail

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 没有找到 xcodebuild，请先安装 Xcode"
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "→ 安装 XcodeGen…"
  brew install xcodegen
fi

cd "$(dirname "$0")/shellx-ai/App"

echo "→ 生成 Xcode 工程…"
xcodegen generate

echo "→ 编译（Release，不签名）…"
xcodebuild \
  -project ShellXAI.xcodeproj \
  -scheme ShellXAI \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

APP="build/Build/Products/Release-iphoneos/ShellXAI.app"
if [ ! -d "$APP" ]; then
  echo "❌ 找不到产物：$APP"
  exit 1
fi

cd ../..
rm -rf Payload ShellXAI.tipa
mkdir -p Payload
cp -R "shellx-ai/App/$APP" Payload/
zip -qry ShellXAI.tipa Payload

echo ""
echo "✅ 完成：$(pwd)/ShellXAI.tipa"
echo "   传到手机后用 TrollStore 打开安装即可"
