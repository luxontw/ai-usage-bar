#!/bin/bash
# AI 用量列（AIUsageBar）：編譯、安裝、檢查，然後啟動。
# 用法：bash build.sh（在這個資料夾裡，或用完整路徑執行；資料夾放在哪裡都可以）
#
# 安裝成三個程序（主 app＋兩個內含的小幫手），讓 macOS 27 和 Thaw 之類的選單列管理工具
# 把「天氣」「Codex」「Claude」當成三個不同的 app，各自顯示或隱藏。
set -u

VERSION="1.1"
BUILD_NUMBER="2"

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SUPPORT="$HOME/Library/Application Support/AIUsageBar"
LOG="$SRC/build.log"

exec > >(tee "$LOG") 2>&1

echo "== AIUsageBar ${VERSION} build $(date '+%Y-%m-%d %H:%M:%S')"
echo "macOS $(sw_vers -productVersion) ($(uname -m))"
echo "source: $SRC"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "❌ 找不到 Swift 編譯器。請先執行：xcode-select --install ，裝好後再跑一次這個指令。"
  exit 1
fi
xcrun swiftc --version 2>&1 | head -1

# Thaw's "Full" hiding method on macOS 27 needs the app in /Applications.
if [ -w /Applications ]; then
  DEST="/Applications"
else
  DEST="$HOME/Applications"
  echo "⚠️ 沒有 /Applications 的寫入權限，改裝在 ${DEST}（用 Thaw 時請把隱藏方式設成 Native）"
fi
APP="$DEST/AIUsageBar.app"
echo "install to: $APP"

if pkill -x AIUsageBar 2>/dev/null; then
  echo "stopped the running AIUsageBar processes"
  sleep 1
fi

# Move the copy from the first install (~/Applications) to the Trash.
OLD="$HOME/Applications/AIUsageBar.app"
if [ "$APP" != "$OLD" ] && [ -d "$OLD" ]; then
  mv "$OLD" "$HOME/.Trash/AIUsageBar-old-$(date +%Y%m%d%H%M%S).app" && echo "moved the old copy in ~/Applications to the Trash"
fi

rm -rf "$APP.building"
BUILD="$APP.building"
mkdir -p "$BUILD/Contents/MacOS" "$BUILD/Contents/Resources" "$BUILD/Contents/Helpers" "$SUPPORT/icons"

# The app keeps its log (app.log) and looks for custom logos (icons/) in the folder it was built from.
SRC_XML="$(printf '%s' "$SRC" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g')"

write_plist() { # $1 = path, $2 = bundle id, $3 = name, $4 = display name, $5 = extra keys
  cat > "$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AIUsageBarSourceDir</key>
	<string>$SRC_XML</string>
	<key>CFBundleDevelopmentRegion</key>
	<string>zh_TW</string>
	<key>CFBundleDisplayName</key>
	<string>$4</string>
	<key>CFBundleExecutable</key>
	<string>AIUsageBar</string>
	<key>CFBundleIdentifier</key>
	<string>$2</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>$3</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$VERSION</string>
	<key>CFBundleVersion</key>
	<string>$BUILD_NUMBER</string>
	<key>LSMinimumSystemVersion</key>
	<string>13.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
$5
</dict>
</plist>
PLIST
}

LOCATION_KEYS='	<key>NSLocationUsageDescription</key>
	<string>用你所在的位置在選單列顯示天氣。</string>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>用你所在的位置在選單列顯示天氣。</string>'

# Every .swift file under Sources/, in a fixed order.
SOURCES=()
while IFS= read -r FILE; do
  SOURCES+=("$FILE")
done < <(find "$SRC/Sources" -name '*.swift' -type f | LC_ALL=C sort)

echo "== compiling ${#SOURCES[@]} files"
if [ "${#SOURCES[@]}" -eq 0 ] || ! xcrun swiftc -O -swift-version 5 -parse-as-library \
    -target "$(uname -m)-apple-macos13.0" \
    -o "$BUILD/Contents/MacOS/AIUsageBar" \
    "${SOURCES[@]}"; then
  echo "❌ BUILD FAILED（編譯失敗，錯誤訊息在上面）"
  rm -rf "$BUILD"
  exit 1
fi
echo "✅ compiled"

write_plist "$BUILD/Contents/Info.plist" "local.aiusagebar.app" "AIUsageBar" "AI 用量列" "$LOCATION_KEYS"

for ROLE in Codex Claude; do
  LOWER="$(echo "$ROLE" | tr '[:upper:]' '[:lower:]')"
  HELPER="$BUILD/Contents/Helpers/AIUsageBar $ROLE.app"
  mkdir -p "$HELPER/Contents/MacOS" "$HELPER/Contents/Resources"
  cp "$BUILD/Contents/MacOS/AIUsageBar" "$HELPER/Contents/MacOS/AIUsageBar"
  write_plist "$HELPER/Contents/Info.plist" "local.aiusagebar.$LOWER" "AIUsageBar $ROLE" "AI 用量列 $ROLE" ""
done

xattr -cr "$BUILD" 2>/dev/null
# Sign inside-out: the helpers first, then the main app.
for ROLE in Codex Claude; do
  LOWER="$(echo "$ROLE" | tr '[:upper:]' '[:lower:]')"
  codesign --force --sign - --identifier "local.aiusagebar.$LOWER" "$BUILD/Contents/Helpers/AIUsageBar $ROLE.app" 2>&1
done
codesign --force --sign - --identifier local.aiusagebar.app "$BUILD" 2>&1 && echo "✅ signed (ad-hoc)"

rm -rf "$APP"
mv "$BUILD" "$APP"
echo "✅ installed $APP"

if [ -f "$SRC/icons.json" ]; then cp "$SRC/icons.json" "$SUPPORT/icons.json"; fi

echo "== diagnose（如果跳出鑰匙圈視窗詢問 Claude Code-credentials，請按「永遠允許」）"
"$APP/Contents/MacOS/AIUsageBar" --diagnose --preview "$SRC/preview.png"

echo "== launching"
open "$APP"
sleep 6
echo "running processes:"
pgrep -fl "AIUsageBar.app" | sed 's#^#  #'
echo "✅ 完成！選單列會出現三格：天氣、Codex、Claude，在 Thaw 裡是三個獨立的 app。"
