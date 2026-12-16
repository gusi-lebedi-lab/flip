#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
sparkle="$PWD/dist/sparkle-2.11.0"
tmp=$(mktemp -d "$PWD/dist/update-test.XXXXXX")
trap 'if [[ -n ${server:-} ]]; then kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; fi; rm -rf "$tmp"' EXIT
mkdir "$tmp/serve" "$tmp/source"
python3 -u -m http.server 0 --bind 127.0.0.1 --directory "$tmp/serve" > "$tmp/http" 2>&1 &
server=$!
swiftc -F "$sparkle" -Xlinker -rpath -Xlinker @executable_path/../Frameworks tests/updates/main.swift -o "$tmp/Flip"
port=$(awk '/Serving HTTP/{print $6; exit}' "$tmp/http")
test -n "$port"
host="http://127.0.0.1:$port"
swift -e 'import Foundation; import CryptoKit; let key=Curve25519.Signing.PrivateKey();print(key.rawRepresentation.base64EncodedString()); print(key.publicKey.rawRepresentation.base64EncodedString())' > "$tmp/keys"
head -1 "$tmp/keys" > "$tmp/private"
app="$tmp/source/Flip.app"
ditto -x -k dist/Flip-1.4.zip "$tmp/source"
cp "$tmp/Flip" "$app/Contents/MacOS/Flip"
info="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "io.github.gusi-lebedi-lab.test$port" "$info"
plutil -remove NSServices "$info"
plutil -replace SUPublicEDKey -string "$(tail -1 "$tmp/keys")" "$info"
plutil -replace SUFeedURL -string "$host/appcast.xml" "$info"
plutil -insert SUEnableAutomaticChecks -bool YES "$info"
plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$info"
codesign --force -s - "$app"
ditto "$app" "$tmp/Flip.app"
plutil -replace CFBundleVersion -string 1401 "$info"
plutil -replace CFBundleShortVersionString -string 1.4.1 "$info"
codesign --force -s - "$app"
ditto -c -k --norsrc --keepParent "$app" "$tmp/serve/update.zip"
"$sparkle/bin/generate_appcast" --ed-key-file "$tmp/private" --download-url-prefix "$host/" --maximum-deltas 0 "$tmp/serve"
test -f "$tmp/serve/appcast.xml"
case "${1:-valid}" in
    valid) ;;
    feed) sed -i '' 's/1401/1402/g' "$tmp/serve/appcast.xml" ;;
    archive) printf 'x' >> "$tmp/serve/update.zip" ;;
    *) exit 64 ;;
esac
if [[ ${1:-valid} != valid ]]; then
    result=0
    "$tmp/Flip.app/Contents/MacOS/Flip" > "$tmp/result" 2>&1 || result=$?
    cat "$tmp/result"
    test "$result" = 2
    if [[ $1 = archive ]]; then grep -q "Code=4005" "$tmp/result"; else grep -q "Code=3002" "$tmp/result"; fi
    test "$(plutil -extract CFBundleVersion raw "$tmp/Flip.app/Contents/Info.plist")" = 1400
    echo "Rejected $1"
    exit 0
fi
"$tmp/Flip.app/Contents/MacOS/Flip" || { cat "$tmp/http"; exit 1; }
for i in {1..175}; do
    if [[ $(plutil -extract CFBundleVersion raw "$tmp/Flip.app/Contents/Info.plist" 2>/dev/null || true) = 1401 ]]; then
        codesign --verify --deep --strict "$tmp/Flip.app"
        echo 'Installed 1401'
        exit 0
    fi
    sleep 0.2
done
cat "$tmp/http"
exit 1
