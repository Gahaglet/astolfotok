#!/bin/bash
set -euo pipefail
mkdir -p Dist
xcodegen generate
xcodebuild -project Astolfotok.xcodeproj -scheme Astolfotok -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath .xcode \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO build 2>&1 | tee Dist/device.log
app=.xcode/Build/Products/Release-iphoneos/Astolfotok.app
plutil -lint "$app/Info.plist"
cmp Resources/astolfo.webp "$app/astolfo.webp"
shasum -a 256 "$app/astolfo.webp"
test -f "$app/astolfo-atlas.png"
file "$app/Astolfotok"
mkdir -p stage/Payload
ditto "$app" stage/Payload/Astolfotok.app
(cd stage && /usr/bin/zip -qr ../Dist/Astolfotok-unsigned.ipa Payload)
unzip -tq Dist/Astolfotok-unsigned.ipa
cp "$app/Frameworks/AstolfotokKit.framework/AstolfotokKit" Dist/AstolfotokKit.dylib
otool -D Dist/AstolfotokKit.dylib
python3 tools/package_app.py "$app"
(cd Dist && shasum -a 256 *.ipa *.deb *.dylib > SHA256SUMS.txt)
