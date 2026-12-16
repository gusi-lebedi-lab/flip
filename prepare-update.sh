#!/bin/bash
# Prepare signed distribution files locally. This command never publishes them.
set -euo pipefail
cd "$(dirname "$0")"
sparkle=$(bash sparkle.sh)
id=$(plutil -extract CFBundleIdentifier raw Info.plist)
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
version=${version%.0}
name="Flip-$version.zip"
file="dist/$name"
key=$("$sparkle/bin/generate_keys" --account "$id" -p)
[[ "$key" == "$(plutil -extract SUPublicEDKey raw Info.plist)" ]] || exit 1
stage=$(mktemp -d "$PWD/dist/feed.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto -x -k "$file" "$stage/check"
codesign --verify --deep --strict "$stage/check/Flip.app"
cmp Info.plist "$stage/check/Flip.app/Contents/Info.plist"
mkdir "$stage/distribution"
cp "$file" "$stage/distribution/"
"$sparkle/bin/generate_appcast" --account "$id" --maximum-deltas 0 \
    --download-url-prefix "https://raw.githubusercontent.com/gusi-lebedi-lab/flip/v$version/downloads/" \
    "$stage/distribution"
feed="$stage/distribution/appcast.xml"
cp "$feed" dist/candidate-appcast.xml
swift tests/updates/verify.swift "$feed" "$file"
grep -Fq "<sparkle:bundleIdentifier>$id</sparkle:bundleIdentifier>" "$feed"
grep -Fq "v$version/downloads/$name" "$feed"
mkdir -p downloads
cp "$file" "downloads/$name"
cp "$feed" appcast.xml
