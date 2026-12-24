#!/usr/bin/env bash
# Build a universal DMG without replacing the app used for local development.
set -euo pipefail
cd "$(dirname "$0")/.."

plist=Resources/Info.plist
plutil -lint "$plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
minimum="$(plutil -extract LSMinimumSystemVersion raw "$plist")"
name="WindowGlow-${version}-macOS-universal.dmg"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
mkdir -p build
stage="$(mktemp -d "$PWD/build/package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

app="$stage/disk/WindowGlow.app"
binary="$app/Contents/MacOS/WindowGlow"
mkdir -p "$app/Contents/MacOS"
cp "$plist" "$app/Contents/Info.plist"
mkdir -p "$app/Contents/Resources"
cp Resources/WindowGlow.icns "$app/Contents/Resources/"
for arch in arm64 x86_64; do
    echo "Building WindowGlow $version ($arch)"
    xcrun swiftc -O -module-name WindowGlow -sdk "$sdk" \
        -target "${arch}-apple-macosx${minimum}" \
        Sources/WindowGlow/*.swift -o "$stage/$arch"
done
lipo -create "$stage/arm64" "$stage/x86_64" -output "$binary"
lipo "$binary" -verify_arch arm64
lipo "$binary" -verify_arch x86_64
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"

ln -s /Applications "$stage/disk/Applications"
hdiutil create -volname WindowGlow -srcfolder "$stage/disk" \
    -format UDZO -fs HFS+ "$stage/$name"
hdiutil verify "$stage/$name"
mv "$stage/$name" build/
cd build
shasum -a 256 "$name" > "$name.sha256"
cat "$name.sha256"
