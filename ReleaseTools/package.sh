#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(cat ReleaseTools/version.txt)
mkdir -p .build 发布/$version
tmp=$(mktemp -d "$PWD/.build/pack.XXXXXX")
cleanup_staging() {
    # Only the private staging directory created by this invocation.
    case "$tmp" in
        "$PWD"/.build/pack.??????) rm -r -- "$tmp" ;;
    esac
}
trap cleanup_staging EXIT
mkdir "$tmp/一眼"
app='一眼.app'
out="Peek-$version-macOS.dmg"
codesign --verify --strict --deep --all-architectures "$app"
archs=$(lipo -archs "$app/Contents/MacOS/Yiyan")
[[ "$archs" == *arm64* && "$archs" == *x86_64* ]]
ditto --noqtn --norsrc --noextattr "$app" "$tmp/一眼/$app"
cp -X ReleaseTools/安装与使用.txt ReleaseTools/Quick-Start.txt "$tmp/一眼/"
ln -s /Applications "$tmp/一眼/Applications"
codesign --verify --strict --deep --all-architectures "$tmp/一眼/$app"
hdiutil create -volname "Peek · 一眼 $version" -fs HFS+ -srcfolder "$tmp/一眼" -format UDZO -imagekey zlib-level=9 "$tmp/$out"
hdiutil verify "$tmp/$out"
mv "$tmp/$out" "发布/$version/$out"
cp -X ReleaseTools/安装与使用.txt ReleaseTools/Quick-Start.txt 发布/$version/
(
    cd 发布/$version
    shasum -a 256 "$out" > SHA256.txt
    shasum -a 256 -c SHA256.txt
    ls -lh
)
