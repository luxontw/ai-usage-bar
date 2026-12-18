#!/bin/bash
# AI 用量列（ai-usage-bar）：編譯、安裝、檢查，然後啟動。
# 用法：bash build.sh（在這個資料夾裡，或用完整路徑執行；資料夾放在哪裡都可以）
# 版本號在 VERSION；給 GitHub Releases 用的通用版本由 scripts/package.sh 產生。
#
# 安裝成三個程序（主 app＋兩個內含的小幫手），讓 macOS 27 和 Thaw 之類的選單列管理工具
# 把「天氣」「Codex」「Claude」當成三個不同的 app，各自顯示或隱藏。
set -u

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
VERSION="$(tr -d '[:space:]' < "$SRC/VERSION")"
SUPPORT="$HOME/Library/Application Support/AIUsageBar"
LOG="$SRC/build.log"

exec > >(tee "$LOG") 2>&1

echo "== AI Usage Bar ${VERSION} build $(date '+%Y-%m-%d %H:%M:%S')"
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
  echo "stopped the running AI Usage Bar processes"
  sleep 1
fi

# Remove copies installed as "AI Usage Bar.app" for a short while, so the same app is not there twice.
for OLD in "$DEST/AI Usage Bar.app" "$HOME/Applications/AI Usage Bar.app"; do
  if [ -d "$OLD" ]; then
    rm -rf "$OLD" && echo "removed $OLD"
  fi
done
# Move the copy from the first install (~/Applications) to the Trash.
OLD="$HOME/Applications/AIUsageBar.app"
if [ "$APP" != "$OLD" ] && [ -d "$OLD" ]; then
  mv "$OLD" "$HOME/.Trash/AIUsageBar-old-$(date +%Y%m%d%H%M%S).app" && echo "moved the old copy in ~/Applications to the Trash"
fi

BUILD="$APP.building"
rm -rf "$BUILD"
mkdir -p "$SUPPORT/icons"

# The app keeps its log (app.log) and looks for custom logos (icons/) in the folder it was built from.
if ! bash "$SRC/scripts/make-bundle.sh" "$BUILD" --source-dir "$SRC"; then
  echo "❌ BUILD FAILED（編譯失敗，錯誤訊息在上面）"
  rm -rf "$BUILD"
  exit 1
fi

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
