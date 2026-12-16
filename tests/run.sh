#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
node test.js
mkdir -p dist
tmp=$(mktemp -d "$PWD/dist/test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
cp Flip.js "$tmp/"
swiftc -D FLIP_TEST src/*.swift tests/Integration.swift -o "$tmp/editor"
"$tmp/editor" --self-test
"$tmp/editor"
