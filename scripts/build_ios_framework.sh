#!/bin/bash
#
# iOS 插件 framework 编译脚本（无需 xcodeproj，直接用 clang 编译并组装 framework）
# 用途：本地 Mac 编译 或 GitHub Actions macOS runner 编译
#
# 前置条件：
#   1. Vendor/linphone.framework        （linphone-sdk 5.1.x Apple 包里的 C API framework，
#      目录名小写 linphone.framework；兼容旧命名 Linphone.framework）
#      或 Vendor/linphone-sdk-apple.zip  （linphone-sdk Apple 二进制包，脚本自动解压，
#      兼容 apple-darwin 目录结构及 xcframework 真机 slice）
#   2. Vendor/DCUniMPHeaders/DCUniMP/*.h （DCloud iOS 离线 SDK 的插件头文件，
#      目录结构必须带 DCUniMP 这一层）
#
# 产物：build/YzmLinphone.framework
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/YzmLinphone"
VENDOR="$ROOT/Vendor"
OUT_DIR="$ROOT/build"
OUT_FW="$OUT_DIR/YzmLinphone.framework"

# ------------------------------------------------------------------
# 1. 定位/解压 linphone.framework（C API，5.x 无 ObjC wrapper）
# ------------------------------------------------------------------
LINPHONE_FW=""
if [[ -d "$VENDOR/Linphone.framework" ]]; then
    LINPHONE_FW="$VENDOR/Linphone.framework"
elif [[ -d "$VENDOR/linphone.framework" ]]; then
    LINPHONE_FW="$VENDOR/linphone.framework"
else
    ZIP_FILE="${LINPHONE_ZIP:-$VENDOR/linphone-sdk-apple.zip}"
    if [[ -f "$ZIP_FILE" ]]; then
        echo "==> 解压 linphone-sdk: $ZIP_FILE"
        rm -rf "$VENDOR/linphone-sdk-extracted"
        mkdir -p "$VENDOR/linphone-sdk-extracted"
        unzip -q "$ZIP_FILE" -d "$VENDOR/linphone-sdk-extracted"
        # 兼容 Frameworks/（5.1.x）与 XCFrameworks/（5.2+，仅取真机 slice），排除模拟器
        LINPHONE_FW=$(find "$VENDOR/linphone-sdk-extracted" -maxdepth 8 \
            -type d \( -name "linphone.framework" -o -name "Linphone.framework" \) \
            | grep -vi simulator | head -n 1)
    fi
fi
if [[ -z "$LINPHONE_FW" || ! -d "$LINPHONE_FW" ]]; then
    echo "错误：找不到 linphone.framework" >&2
    echo "请将 linphone-sdk 5.1.x 的 linphone.framework 放到 Vendor/ 下，" >&2
    echo "或将 Apple 二进制 zip 放到 Vendor/linphone-sdk-apple.zip" >&2
    exit 1
fi
echo "==> linphone.framework: $LINPHONE_FW"
# 链接名 = framework 目录名（C API 包为小写 linphone）
LINPHONE_LINK_NAME=$(basename "$LINPHONE_FW" .framework)

# ------------------------------------------------------------------
# 2. 检查 DCUniMP 头文件
# ------------------------------------------------------------------
DCUNI_HEADERS="$VENDOR/DCUniMPHeaders"
if [[ ! -f "$DCUNI_HEADERS/DCUniMP/DCUniModule.h" ]]; then
    echo "错误：找不到 $DCUNI_HEADERS/DCUniMP/DCUniModule.h" >&2
    echo "请从 DCloud iOS 离线 SDK 的 DCUniMP.xcframework 中拷贝头文件：" >&2
    echo "  cp -R DCUniMP.xcframework/ios-arm64/DCUniMP.framework/Headers Vendor/DCUniMPHeaders/DCUniMP" >&2
    exit 1
fi

# ------------------------------------------------------------------
# 3. 编译（真机 arm64）
# ------------------------------------------------------------------
SDK_PATH=$(xcrun --sdk iphoneos --show-sdk-path)
echo "==> iPhoneOS SDK: $SDK_PATH"

rm -rf "$OUT_FW"
mkdir -p "$OUT_FW/Headers"

# DCUniModule/DCUniSDKInstance 等类符号由宿主 App（DCloud 基座）在运行时提供，
# 链接时允许未定义的 ObjC 符号，否则报 _OBJC_CLASS_$_DCUniModule 未定义
clang -x objective-c \
    -arch arm64 \
    -fobjc-arc \
    -isysroot "$SDK_PATH" \
    -miphoneos-version-min=12.0 \
    -F "$(dirname "$LINPHONE_FW")" \
    -I "$DCUNI_HEADERS" \
    -I "$SRC" \
    -framework Foundation \
    -framework UIKit \
    -framework AVFoundation \
    -framework UserNotifications \
    -framework Network \
    -framework CoreTelephony \
    -framework AudioToolbox \
    -framework SystemConfiguration \
    -framework "$LINPHONE_LINK_NAME" \
    -dynamiclib \
    -undefined dynamic_lookup \
    -install_name "@rpath/YzmLinphone.framework/YzmLinphone" \
    -current_version 1.0.1 \
    -compatibility_version 1.0.1 \
    -o "$OUT_FW/YzmLinphone" \
    "$SRC"/*.m

# ------------------------------------------------------------------
# 4. 组装 framework（二进制 + 头文件 + Info.plist + ad-hoc 签名）
# ------------------------------------------------------------------
cp "$SRC"/*.h "$OUT_FW/Headers/"

cat > "$OUT_FW/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>zh_CN</string>
	<key>CFBundleExecutable</key>
	<string>YzmLinphone</string>
	<key>CFBundleIdentifier</key>
	<string>com.yzm.linphone.YzmLinphone</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>YzmLinphone</string>
	<key>CFBundlePackageType</key>
	<string>FMWK</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0.1</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>MinimumOSVersion</key>
	<string>12.0</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$OUT_FW"

echo "==> 编译完成: $OUT_FW"
ls -lh "$OUT_FW"
