#!/bin/bash
# Builds the release, checks it and writes a disk image with its checksum to dist/. Publishes nothing.
# Always signed ad-hoc: a free development certificate contains the name and e-mail address of its owner.
set -euo pipefail
cd "$(dirname "$0")/.."
app=$(SIGN_ID=- scripts/build.sh Release | tail -1)
scripts/verify-bundle.sh "$app"
if codesign -dvv "$app" 2>&1 | grep '^Authority=' >/dev/null; then echo "error: the app carries a personal certificate" >&2; exit 1; fi
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
name=$(basename "$app" .app)
work=$(mktemp -d); mount="$work/mount"
trap 'hdiutil detach "$mount" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
mkdir -p "$work/content" "$mount" dist
ditto "$app" "$work/content/$name.app"
cp LICENSE "$work/content/LICENSE.txt"
ln -s /Applications "$work/content/Applications"
image="dist/$name-$version.dmg"
rm -f "$image" "$image.sha256"
hdiutil create -quiet -volname "$name $version" -srcfolder "$work/content" -format UDZO -fs HFS+ "$image"
# What people get is the image, so the app is checked again from inside it.
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mount" "$image"
scripts/verify-bundle.sh "$mount/$name.app"
(cd dist && shasum -a 256 "$(basename "$image")" | tee "$(basename "$image").sha256" && shasum -c "$(basename "$image").sha256")
du -h "$image" | cut -f1
