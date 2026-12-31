#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
MACOS_DIR="${ROOT_DIR}/apps/macos"
DIST_DIR="${ROOT_DIR}/dist"
APP_NAME="ClassFlow"
APP_VERSION=$(python3 - "${ROOT_DIR}/packages/core-engine/Sources/ClassFlowCore/ClassFlowVersion.swift" <<'PYVERSION'
import pathlib, re, sys
source = pathlib.Path(sys.argv[1]).read_text()
match = re.search(r'version = "([0-9]+\.[0-9]+\.[0-9]+)"', source)
if match is None:
    raise SystemExit("Missing semantic App version")
print(match.group(1))
PYVERSION
)
BUILD_NUMBER="66"
BUNDLE_DIR="${DIST_DIR}/${APP_NAME}.app"
DMG_NAME="${APP_NAME}-${APP_VERSION}-macOS-arm64.dmg"

echo "============================================================"
echo " Packaging ClassFlow for macOS (Apple Silicon arm64)"
echo " Including Native WidgetKit Extension (.appex)"
echo "============================================================"

# 1. Compile Release Binary
echo "[1/6] Building release binary..."
cd "${MACOS_DIR}"
swift build -c release

RELEASE_BIN="${MACOS_DIR}/.build/release/${APP_NAME}"
if [[ ! -f "${RELEASE_BIN}" ]]; then
    echo "Error: Release binary not found at ${RELEASE_BIN}"
    exit 1
fi

# 2. Prepare .app Bundle Structure
echo "[2/6] Constructing ${APP_NAME}.app bundle..."
mkdir -p "${DIST_DIR}"
rm -rf "${BUNDLE_DIR}" "${DIST_DIR}/${DMG_NAME}" "${DIST_DIR}/${APP_NAME}-${APP_VERSION}-macOS-arm64.zip"*
mkdir -p "${BUNDLE_DIR}/Contents/MacOS"
mkdir -p "${BUNDLE_DIR}/Contents/Resources"
mkdir -p "${BUNDLE_DIR}/Contents/PlugIns"

cp "${RELEASE_BIN}" "${BUNDLE_DIR}/Contents/MacOS/${APP_NAME}"
chmod +x "${BUNDLE_DIR}/Contents/MacOS/${APP_NAME}"
ln -sf "${APP_NAME}" "${BUNDLE_DIR}/Contents/MacOS/classflow-mcp"
if [ -f "${MACOS_DIR}/Resources/AppIcon.icns" ]; then
    cp "${MACOS_DIR}/Resources/AppIcon.icns" "${BUNDLE_DIR}/Contents/Resources/AppIcon.icns"
fi

# 3. Write Info.plist
echo "[3/6] Generating Info.plist..."
cat << EOF > "${BUNDLE_DIR}/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>ClassFlow</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>org.classflow.ClassFlow</string>
    <key>CFBundleName</key>
    <string>ClassFlow</string>
    <key>CFBundleDisplayName</key>
    <string>ClassFlow 课程表</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.8</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSCalendarsUsageDescription</key>
    <string>ClassFlow 需要访问系统日历，以便将您的课程日程同步至系统日历中。</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>ClassFlow 需要完整访问系统日历权限，以便自动创建专属课程表日历并在调课停课时保持同步。</string>
    <key>NSRemindersUsageDescription</key>
    <string>ClassFlow 需要提醒权限以便发送上课前提醒。</string>
    <key>NSUserNotificationAlertStyle</key>
    <string>alert</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>org.classflow.ClassFlow</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>classflow</string>
            </array>
        </dict>
    </array>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 ClassFlow Contributors. Licensed under Apache-2.0.</string>
</dict>
</plist>
EOF

# 4. Compile and Embed WidgetKit Extension (.appex)
echo "[4/6] Compiling and embedding WidgetKit Extension (ClassFlowWidgets.appex)..."
WIDGET_DIR="${BUNDLE_DIR}/Contents/PlugIns/ClassFlowWidgets.appex"
CLANG_CACHE_DIR="$(mktemp -d /tmp/classflow-clang-cache-XXXXXX)"
STAGING_DIR="${DIST_DIR}/staging"
cleanup() {
    rm -rf "${CLANG_CACHE_DIR}" "${STAGING_DIR}"
}
trap cleanup EXIT

mkdir -p "${WIDGET_DIR}/Contents/MacOS"
mkdir -p "${WIDGET_DIR}/Contents/Resources"

WIDGET_DATA_SRC="${MACOS_DIR}/Sources/Widgets"
COLOR_HEX_SRC="${MACOS_DIR}/Sources/UI/Components/Color+Hex.swift"
SDK_PATH=$(xcrun --show-sdk-path --sdk macosx)

swiftc \
    -module-cache-path "${CLANG_CACHE_DIR}" \
    -parse-as-library \
    -application-extension \
    -DWIDGET_EXTENSION \
    -target arm64-apple-macos15.8 \
    -sdk "${SDK_PATH}" \
    -framework WidgetKit \
    -framework SwiftUI \
    -framework AppKit \
    -framework Foundation \
    -Xlinker -e -Xlinker _NSExtensionMain \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -Xlinker -rpath -Xlinker @executable_path/../../../../Frameworks \
    -O \
    -o "${WIDGET_DIR}/Contents/MacOS/ClassFlowWidgets" \
    "${COLOR_HEX_SRC}" \
    "${WIDGET_DATA_SRC}/WidgetModels.swift" \
    "${WIDGET_DATA_SRC}/WidgetDataStore.swift" \
    "${WIDGET_DATA_SRC}/WidgetWeekLayoutEngine.swift" \
    "${WIDGET_DATA_SRC}/WidgetWeekGridView.swift" \
    "${WIDGET_DATA_SRC}/WidgetSharedComponents.swift" \
    "${WIDGET_DATA_SRC}/NextAndTodayWidgetViews.swift" \
    "${WIDGET_DATA_SRC}/WeekOverviewWidgetView.swift" \
    "${WIDGET_DATA_SRC}/ClassFlowWidgetExtension.swift"

chmod +x "${WIDGET_DIR}/Contents/MacOS/ClassFlowWidgets"

# Verify WidgetKit extension Mach-O entry point and Swift bundle metadata
WIDGET_BIN="${WIDGET_DIR}/Contents/MacOS/ClassFlowWidgets"
python3 - "${WIDGET_BIN}" <<'PYVERIFY'
import re
import subprocess
import sys

binary = sys.argv[1]
nm_out = subprocess.check_output(["nm", "-u", binary], text=True)
if "_NSExtensionMain" not in nm_out.splitlines():
    raise SystemExit("ERROR: _NSExtensionMain missing from undefined symbols")

otool_l = subprocess.check_output(["otool", "-l", binary], text=True)
if "sectname __swift5_entry" not in otool_l:
    raise SystemExit("ERROR: __swift5_entry section missing from widget binary")

text_match = re.search(r"segname __TEXT\s+vmaddr\s+(0x[0-9a-fA-F]+)", otool_l)
main_match = re.search(r"cmd LC_MAIN\s+cmdsize\s+\d+\s+entryoff\s+(\d+)", otool_l)
if not text_match or not main_match:
    raise SystemExit("ERROR: Failed to parse __TEXT vmaddr or LC_MAIN entryoff")

text_vmaddr = int(text_match.group(1), 16)
entry_offset = int(main_match.group(1))

otool_iv = subprocess.check_output(["otool", "-Iv", binary], text=True)
in_stubs = False
stub_vmaddr = None
for line in otool_iv.splitlines():
    if line.startswith("Indirect symbols for "):
        in_stubs = "(__TEXT,__stubs)" in line
        continue
    if in_stubs and line.strip().endswith("_NSExtensionMain"):
        parts = line.split()
        stub_vmaddr = int(parts[0], 16)
        break

if stub_vmaddr is None:
    raise SystemExit("ERROR: _NSExtensionMain stub not found in (__TEXT,__stubs)")

expected_offset = stub_vmaddr - text_vmaddr
if entry_offset != expected_offset:
    raise SystemExit(
        f"ERROR: LC_MAIN entryoff ({entry_offset}) != _NSExtensionMain stub offset ({expected_offset})"
    )

print(
    f"Verified ClassFlowWidgets Mach-O: LC_MAIN entryoff={entry_offset} matches _NSExtensionMain stub (0x{stub_vmaddr:x})"
)
PYVERIFY

cat << EOF > "${WIDGET_DIR}/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>ClassFlow 课程小组件</string>
    <key>CFBundleExecutable</key>
    <string>ClassFlowWidgets</string>
    <key>CFBundleIdentifier</key>
    <string>org.classflow.ClassFlow.ClassFlowWidgets</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>ClassFlowWidgets</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>DTPlatformName</key>
    <string>macosx</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.8</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
EOF

# Code signing appex extension and application bundle with App Sandbox entitlements
echo "Code signing ClassFlowWidgets.appex and ClassFlow.app with Sandbox entitlements..."
codesign --force --sign - --entitlements "${MACOS_DIR}/Entitlements/ClassFlowWidgets.entitlements" "${WIDGET_DIR}"
codesign --force --sign - --entitlements "${MACOS_DIR}/Entitlements/ClassFlow.entitlements" "${BUNDLE_DIR}"

# Install / update to /Applications if writable and register with macOS
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ "${CLASSFLOW_SKIP_INSTALL:-0}" == "1" ]]; then
    echo "Skipping local installation and widget registration."
elif [[ -d "/Applications" && -w "/Applications" ]]; then
    echo "Installing updated ClassFlow.app into /Applications..."
    rm -rf "/Applications/ClassFlow.app"
    cp -R "${BUNDLE_DIR}" "/Applications/ClassFlow.app"
    if [[ -x "${LSREGISTER}" ]]; then
        "${LSREGISTER}" -f -R "/Applications/ClassFlow.app" || true
    fi
    pluginkit -a "/Applications/ClassFlow.app/Contents/PlugIns/ClassFlowWidgets.appex" || true
    pluginkit -e use -i org.classflow.ClassFlow.ClassFlowWidgets || true
    killall -9 chronod NotificationCenter 2>/dev/null || true
else
    if [[ -x "${LSREGISTER}" ]]; then
        "${LSREGISTER}" -f -R "${BUNDLE_DIR}" || true
    fi
    pluginkit -a "${BUNDLE_DIR}/Contents/PlugIns/ClassFlowWidgets.appex" || true
    pluginkit -e use -i org.classflow.ClassFlow.ClassFlowWidgets || true
    killall -9 chronod NotificationCenter 2>/dev/null || true
fi

# 5. Create ZIP Distribution
echo "[5/6] Creating ZIP archive..."
cd "${DIST_DIR}"
ditto -c -k --sequesterRsrc --keepParent "${APP_NAME}.app" "${APP_NAME}-${APP_VERSION}-macOS-arm64.zip"

# 6. Create DMG Disk Image with Applications symlink
echo "[6/6] Building Apple DMG disk image..."
rm -rf "${STAGING_DIR}"
mkdir -p "${STAGING_DIR}"
cp -R "${BUNDLE_DIR}" "${STAGING_DIR}/"
ln -s /Applications "${STAGING_DIR}/Applications"

hdiutil create \
    -volname "ClassFlow ${APP_VERSION}" \
    -srcfolder "${STAGING_DIR}" \
    -ov \
    -format UDZO \
    "${DIST_DIR}/${DMG_NAME}"

rm -rf "${STAGING_DIR}"

# Generate Checksums
cd "${DIST_DIR}"
shasum -a 256 "${DMG_NAME}" > "${DMG_NAME}.sha256"
shasum -a 256 "${APP_NAME}-${APP_VERSION}-macOS-arm64.zip" > "${APP_NAME}-${APP_VERSION}-macOS-arm64.zip.sha256"

echo "============================================================"
echo " Packaging Complete!"
echo " Artifacts in ${DIST_DIR}:"
ls -lh "${DIST_DIR}"
echo ""
echo " PlugIns in ${APP_NAME}.app:"
ls -lh "${BUNDLE_DIR}/Contents/PlugIns"
echo "============================================================"
