#!/bin/bash
# Builds AIUsageBar.app: one executable in three app bundles (the main app and two helpers),
# signed ad-hoc. build.sh uses it to install on this Mac, scripts/package.sh for GitHub Releases.
#
# usage: scripts/make-bundle.sh OUTPUT.app [--source-dir DIR] [--arch ARCH]...
#   --source-dir DIR  writes DIR into Info.plist: the app keeps app.log there and looks for icons/
#                     in it. Leave it out for a copy that runs on other Macs.
#   --arch ARCH       arm64 or x86_64; give both for a universal app. Default: this Mac's.
#
# The version comes from the VERSION file; the build number is the number of git commits
# (or $BUILD_NUMBER).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
BUILD_NUMBER="${BUILD_NUMBER:-$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 1)}"
MIN_MACOS="13.0"

OUT=""
SOURCE_DIR=""
ARCHS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --source-dir) SOURCE_DIR="$2"; shift 2 ;;
    --arch) ARCHS+=("$2"); shift 2 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) OUT="$1"; shift ;;
  esac
done
if [ -z "$OUT" ]; then
  echo "usage: $0 OUTPUT.app [--source-dir DIR] [--arch ARCH]..." >&2
  exit 2
fi
if [ "${#ARCHS[@]}" -eq 0 ]; then ARCHS=("$(uname -m)"); fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Every .swift file under Sources/, in a fixed order.
SOURCES=()
while IFS= read -r FILE; do
  SOURCES+=("$FILE")
done < <(find "$ROOT/Sources" -name '*.swift' -type f | LC_ALL=C sort)
if [ "${#SOURCES[@]}" -eq 0 ]; then
  echo "no .swift files in $ROOT/Sources" >&2
  exit 1
fi

echo "== compiling ${#SOURCES[@]} files for ${ARCHS[*]} (version $VERSION, build $BUILD_NUMBER)"
BINARIES=()
for ARCH in "${ARCHS[@]}"; do
  xcrun swiftc -O -swift-version 5 -parse-as-library \
    -target "$ARCH-apple-macos$MIN_MACOS" \
    -o "$WORK/AIUsageBar-$ARCH" \
    "${SOURCES[@]}"
  BINARIES+=("$WORK/AIUsageBar-$ARCH")
done
lipo -create -output "$WORK/AIUsageBar" "${BINARIES[@]}"
echo "✅ compiled ($(lipo -archs "$WORK/AIUsageBar"))"

rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources" "$OUT/Contents/Helpers"
cp "$WORK/AIUsageBar" "$OUT/Contents/MacOS/AIUsageBar"
# The icon: scripts/make-icon.swift makes it from Resources/AppIcon/gauge.svg.
ICON="$ROOT/Resources/AppIcon/AppIcon.icns"
cp "$ICON" "$OUT/Contents/Resources/AppIcon.icns"

xml_escape() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

SOURCE_KEY=""
if [ -n "$SOURCE_DIR" ]; then
  SOURCE_KEY="	<key>AIUsageBarSourceDir</key>
	<string>$(xml_escape "$SOURCE_DIR")</string>"
fi

write_plist() { # $1 = path, $2 = bundle id, $3 = name, $4 = display name, $5 = extra keys
  cat > "$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
$SOURCE_KEY
	<key>CFBundleDevelopmentRegion</key>
	<string>zh_TW</string>
	<key>CFBundleDisplayName</key>
	<string>$4</string>
	<key>CFBundleExecutable</key>
	<string>AIUsageBar</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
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
	<string>$MIN_MACOS</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
$5
</dict>
</plist>
PLIST
  plutil -lint -s "$1"
}

LOCATION_KEYS='	<key>NSLocationUsageDescription</key>
	<string>用你所在的位置在選單列顯示天氣。</string>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>用你所在的位置在選單列顯示天氣。</string>'

write_plist "$OUT/Contents/Info.plist" "local.aiusagebar.app" "AIUsageBar" "AI 用量列" "$LOCATION_KEYS"

for ROLE in Codex Claude; do
  LOWER="$(echo "$ROLE" | tr '[:upper:]' '[:lower:]')"
  HELPER="$OUT/Contents/Helpers/AIUsageBar $ROLE.app"
  mkdir -p "$HELPER/Contents/MacOS" "$HELPER/Contents/Resources"
  cp "$WORK/AIUsageBar" "$HELPER/Contents/MacOS/AIUsageBar"
  cp "$ICON" "$HELPER/Contents/Resources/AppIcon.icns"
  write_plist "$HELPER/Contents/Info.plist" "local.aiusagebar.$LOWER" "AIUsageBar $ROLE" "AI 用量列 $ROLE" ""
done

xattr -cr "$OUT" 2>/dev/null || true
# Sign inside-out: the helpers first, then the main app.
for ROLE in Codex Claude; do
  LOWER="$(echo "$ROLE" | tr '[:upper:]' '[:lower:]')"
  codesign --force --sign - --identifier "local.aiusagebar.$LOWER" "$OUT/Contents/Helpers/AIUsageBar $ROLE.app"
done
codesign --force --sign - --identifier local.aiusagebar.app "$OUT"
echo "✅ signed (ad-hoc)"
