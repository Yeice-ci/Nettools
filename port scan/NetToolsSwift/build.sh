#!/bin/bash
# 网络管理工具 - Swift 版构建打包脚本
# 用法: ./build.sh [-r]   # -r 同时构建 DMG
set -e
cd "$(dirname "$0")"

echo "=== 构建 Release 版本 ==="
swift build -c release 2>&1

echo ""
echo "=== 更新 .app 包 ==="
mkdir -p NetTools.app/Contents/MacOS
cp .build/arm64-apple-macosx/release/NetTools NetTools.app/Contents/MacOS/

echo "✅ 可运行: open NetTools.app"

# 如果带 -r 参数则打包 DMG
if [[ "${1}" == "-r" ]]; then
    echo ""
    echo "=== 打包 DMG ==="
    rm -rf /tmp/NetTools-dmg
    mkdir -p /tmp/NetTools-dmg
    cp -R NetTools.app /tmp/NetTools-dmg/
    ln -sf /Applications /tmp/NetTools-dmg/Applications

    cd ..
    mkdir -p release_swift
    hdiutil create \
        -volname "网络管理工具" \
        -srcfolder /tmp/NetTools-dmg \
        -ov -format UDZO \
        release_swift/NetTools-Swift.dmg

    rm -rf /tmp/NetTools-dmg
    echo "✅ DMG 已生成: release_swift/NetTools-Swift.dmg"
fi
