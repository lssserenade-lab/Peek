#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="一眼.app"
version=$(cat ReleaseTools/version.txt)
publicKey=$(cat ReleaseTools/UpdatePublicKey.txt)
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Yiyan.iconset
if [[ ! -s .build/Yiyan.icns || ReleaseTools/Icon.swift -nt .build/Yiyan.icns || ReleaseTools/Yiyan.png -nt .build/Yiyan.icns ]]; then
    swift -module-cache-path .build/modules ReleaseTools/Icon.swift .build/Yiyan.iconset
    iconutil -c icns .build/Yiyan.iconset -o .build/Yiyan.icns
fi
cp .build/Yiyan.icns "$app/Contents/Resources/Yiyan.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Yiyan</string>
<key>CFBundleIdentifier</key><string>local.huaanwatch.etf588260</string>
<key>CFBundleName</key><string>一眼</string>
<key>CFBundleDisplayName</key><string>一眼</string>
<key>CFBundleIconFile</key><string>Yiyan.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>1200</string>
<key>PeekUpdatePublicKey</key><string>$publicKey</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.finance</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
sources=(Market.swift Quotes.swift USMarket.swift Appearance.swift Switcher.swift Holdings.swift ReleaseFeatures.swift Updates.swift Preferences.swift App.swift)
for arch in arm64 x86_64; do
    swiftc -module-cache-path .build/modules -Osize -whole-module-optimization -module-name Yiyan -target "${arch}-apple-macosx14.0" "${sources[@]}" -o ".build/Yiyan-$arch"
done
lipo -create .build/Yiyan-arm64 .build/Yiyan-x86_64 -output "$app/Contents/MacOS/Yiyan"
strip -x "$app/Contents/MacOS/Yiyan"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict --all-architectures "$app"
lipo -archs "$app/Contents/MacOS/Yiyan"
