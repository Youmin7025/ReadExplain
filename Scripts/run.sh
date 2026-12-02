#!/usr/bin/env bash
# 一键：构建 ReadExplain + 打包 .app + 重启应用
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# 缓存与临时目录放到工作区内，避免沙箱/权限问题
export TMPDIR="$ROOT_DIR/.build/tmp"
export CLANG_MODULE_CACHE_PATH="$ROOT_DIR/.build/module-cache"
mkdir -p "$TMPDIR" "$CLANG_MODULE_CACHE_PATH"

# Swift 6.4 默认构建系统(swiftbuild)在本机初始化失败，改用 native 构建系统
# SwiftUI 宏插件只随 Xcode 的 MacOSX platform 提供，需手动加载
PLUGIN="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib"
EXTRA=()
if [[ -f "$PLUGIN" ]]; then
  EXTRA=(-Xswiftc -load-plugin-library -Xswiftc "$PLUGIN")
fi

swift build -c release --disable-sandbox --build-system native "${EXTRA[@]}"

APP_DIR="$ROOT_DIR/.build/ReadExplain.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$ROOT_DIR/.build/release/ReadExplain" "$APP_DIR/Contents/MacOS/ReadExplain"
cp "$ROOT_DIR/Support/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Support/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

pkill -x ReadExplain 2>/dev/null || true
sleep 1
open "$APP_DIR"
echo "ReadExplain 已启动：$APP_DIR"
