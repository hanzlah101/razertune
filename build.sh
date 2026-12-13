#!/bin/zsh
# Builds RazerTune.app (release) next to this script. Pass --install to copy it to /Applications and launch.
# Version comes from $VERSION (CI sets it from the tag), else the latest git tag.
set -euo pipefail
cd "${0:A:h}"

VERSION=${VERSION:-$(git describe --tags 2>/dev/null | sed 's/^v//' || true)}
VERSION=${VERSION:-0.0.0}

swift build -c release
APP=RazerTune.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/RazerTune" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/MenuIcon.png Resources/MenuIcon@2x.png "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $PWD/$APP ($VERSION)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x RazerTune 2>/dev/null || true
  rm -rf /Applications/RazerTune.app
  cp -R "$APP" /Applications/
  open /Applications/RazerTune.app
  echo "Installed to /Applications"
fi
