#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p dist
stage=$(mktemp -d "$PWD/dist/build.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Flip.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Flip.js Flip.icns "$app/Resources/"
cp Info.plist "$app/"
plutil -lint "$app/Info.plist"
swiftc -O -target arm64-apple-macosx26.0 -module-name Flip src/*.swift -o "$app/MacOS/Flip"
codesign --force -s - "$stage/Flip.app"
codesign --verify --strict "$stage/Flip.app"
cp README.md "Как установить Flip.txt" "$stage/"
ditto -c -k --norsrc "$stage" "$stage.zip"
mv "$stage.zip" dist/Flip-1.3.zip
