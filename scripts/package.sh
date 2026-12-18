#!/bin/bash
# Makes the files for a GitHub release in dist/: a universal AIUsageBar.app (Apple silicon and Intel)
# as AIUsageBar.dmg and AIUsageBar.zip, plus SHA256SUMS.txt.
# usage: bash scripts/package.sh
#
# The file names have no version number, so that
# https://github.com/<owner>/<repo>/releases/latest/download/AIUsageBar.dmg always gives the newest one.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
DIST="$ROOT/dist"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/AIUsageBar.app"

bash "$ROOT/scripts/make-bundle.sh" "$APP" --arch arm64 --arch x86_64

echo "== checking"
codesign --verify --deep --strict "$APP"
for EXECUTABLE in "$APP/Contents/MacOS/AIUsageBar" "$APP/Contents/Helpers/"*.app/Contents/MacOS/AIUsageBar; do
  echo "  $(lipo -archs "$EXECUTABLE")  ${EXECUTABLE#"$STAGE/"}"
done
if /usr/libexec/PlistBuddy -c "Print :AIUsageBarSourceDir" "$APP/Contents/Info.plist" >/dev/null 2>&1; then
  echo "❌ the release build must not point at a source folder" >&2
  exit 1
fi

rm -rf "$DIST"
mkdir -p "$DIST"

echo "== zip"
ditto -c -k --keepParent "$APP" "$DIST/AIUsageBar.zip"

echo "== dmg"
ln -s /Applications "$STAGE/Applications"
# hdiutil sometimes fails with "Resource busy" on CI machines; try a few times.
for ATTEMPT in 1 2 3 4 5; do
  if hdiutil create -volname "AI Usage Bar $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov \
       "$DIST/AIUsageBar.dmg"; then
    break
  fi
  if [ "$ATTEMPT" -eq 5 ]; then exit 1; fi
  echo "hdiutil failed, trying again in 5 seconds"
  sleep 5
done
hdiutil verify "$DIST/AIUsageBar.dmg"

(cd "$DIST" && shasum -a 256 AIUsageBar.dmg AIUsageBar.zip > SHA256SUMS.txt)
echo "✅ AI Usage Bar $VERSION in $DIST:"
ls -l "$DIST"
cat "$DIST/SHA256SUMS.txt"
