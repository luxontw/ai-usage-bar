#!/bin/bash
# AI Usage Bar (ai-usage-bar): builds, installs and checks the app, then starts it.
# usage: bash build.sh (from this folder or by its full path; the folder can be anywhere)
# The version is in VERSION; scripts/package.sh makes the universal build for GitHub Releases.
#
# Installs three processes (the main app and two helpers inside it), so that macOS 27 and menu bar
# managers such as Thaw treat the weather, Codex and Claude items as three apps, shown or hidden separately.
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
  echo "❌ Can't find the Swift compiler. Run xcode-select --install, then run this again."
  exit 1
fi
xcrun swiftc --version 2>&1 | head -1

# Thaw's "Full" hiding method on macOS 27 needs the app in /Applications.
if [ -w /Applications ]; then
  DEST="/Applications"
else
  DEST="$HOME/Applications"
  echo "⚠️ No write access to /Applications; installing in ${DEST} instead"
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
  echo "❌ BUILD FAILED (see the errors above)"
  rm -rf "$BUILD"
  exit 1
fi

rm -rf "$APP"
mv "$BUILD" "$APP"
echo "✅ installed $APP"

if [ -f "$SRC/icons.json" ]; then cp "$SRC/icons.json" "$SUPPORT/icons.json"; fi

echo "== diagnose (if the keychain asks about Claude Code-credentials, choose Always Allow)"
"$APP/Contents/MacOS/AIUsageBar" --diagnose --preview "$SRC/preview.png"

echo "== launching"
open "$APP"
sleep 6
echo "running processes:"
pgrep -fl "AIUsageBar.app" | sed 's#^#  #'
echo "✅ Done. The menu bar shows three items: weather, Codex and Claude."
