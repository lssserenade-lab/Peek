#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(cat ReleaseTools/version.txt)
mount=$(mktemp -d "$PWD/.build/verify.XXXXXX")
image="发布/$version/Peek-$version-macOS.dmg"
if ! hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$mount" "$image"; then
    rmdir "$mount"
    exit 1
fi
cleanup_mount() {
    cd /
    hdiutil detach "$mount" && rmdir "$mount"
}
trap cleanup_mount EXIT
cd "$mount"
ls -la
test "$(readlink Applications)" = '/Applications'
codesign --verify --deep --strict --all-architectures 一眼.app
find 一眼.app -type f
cmp 一眼.app/Contents/MacOS/Yiyan "$OLDPWD/一眼.app/Contents/MacOS/Yiyan"
cmp 一眼.app/Contents/Resources/Yiyan.icns "$OLDPWD/一眼.app/Contents/Resources/Yiyan.icns"
cmp 安装与使用.txt "$OLDPWD/发布/$version/安装与使用.txt"
cmp Quick-Start.txt "$OLDPWD/发布/$version/Quick-Start.txt"
test "$(find 一眼.app -type f | wc -l)" -eq 4
test "$(find . -type f \( -name '*.json' -o -name '*.csv' -o -name '*.swift' \) | wc -l)" -eq 0
cd "$OLDPWD"
(cd 发布/$version && shasum -a 256 -c SHA256.txt)
