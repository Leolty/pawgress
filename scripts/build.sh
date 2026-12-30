#!/bin/bash
# Makes "build/Pawgress.app" for this Mac. With --dist, it runs on every Mac, and the disk image for a release is made as well.
# It is signed ad hoc unless SIGN_IDENTITY names a certificate. If dmgbuild is installed, the disk image gets a nice window.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/Pawgress.app"
mode="${1:-}"
if [[ "$mode" == --dist ]]; then archs=(arm64 x86_64); else archs=("$(uname -m)"); fi

compile() { swift build -c release --triple "$1-apple-macosx14.0" --scratch-path ".build/$1" "${@:2}"; }
running=()
for arch in "${archs[@]}"; do compile "$arch" --product Pawgress & running+=($!); done
for one in "${running[@]}"; do wait "$one"; done
programs=()
for arch in "${archs[@]}"; do programs+=("$(compile "$arch" --show-bin-path)/Pawgress"); done
compile "$(uname -m)" --product pawshot
pawshot="$(compile "$(uname -m)" --show-bin-path)/pawshot"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Pictures"
lipo -create -output "$app/Contents/MacOS/Pawgress" "${programs[@]}"
cp Art/Pictures/*.webp "$app/Contents/Resources/Pictures/"
rm "$app/Contents/Resources/Pictures/icon.webp"
cp LICENSE "$app/Contents/Resources/"
cp App/Info.plist "$app/Contents/Info.plist"
for key in CFBundleShortVersionString CFBundleVersion; do plutil -replace "$key" -string "$(cat VERSION)" "$app/Contents/Info.plist"; done
"$pawshot" icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
rm -rf build/AppIcon.iconset
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "$app $(cat VERSION) for $(lipo -archs "$app/Contents/MacOS/Pawgress")"
[[ "$mode" == --dist ]] || exit 0

image="build/Pawgress.dmg"
rm -f "$image"
if command -v dmgbuild > /dev/null; then
    dmgbuild -s App/dmg.py Pawgress "$image"
else
    folder="$(mktemp -d)"
    cp -R "$app" "$folder/"
    ln -s /Applications "$folder/Applications"
    hdiutil create -quiet -volname Pawgress -srcfolder "$folder" -format UDZO "$image"
    rm -rf "$folder"
fi
(cd build && shasum -a 256 Pawgress.dmg | tee Pawgress.dmg.sha256)
