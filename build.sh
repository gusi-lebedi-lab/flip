#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sparkle=$(bash sparkle.sh)
mkdir -p dist
stage=$(mktemp -d "$PWD/dist/build.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Flip.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Flip.js Flip.icns "$app/Resources/"
cp Info.plist "$app/"
plutil -lint "$app/Info.plist"
mkdir -p "$app/Frameworks"
ditto "$sparkle/Sparkle.framework" "$app/Frameworks/Sparkle.framework"
cp "$sparkle/LICENSE" "$app/Resources/Sparkle-LICENSE.txt"
swiftc -O -F "$sparkle" -Xlinker -rpath -Xlinker @executable_path/../Frameworks -target arm64-apple-macosx26.0 -module-name Flip src/*.swift -o "$app/MacOS/Flip"
codesign --force -s - "$stage/Flip.app"
codesign --verify --deep --strict "$stage/Flip.app"
cp README.md "Как установить Flip.txt" "$stage/"
ditto -c -k --norsrc "$stage" "$stage.zip"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
mv "$stage.zip" "dist/Flip-${version%.0}.zip"
