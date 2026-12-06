#!/bin/zsh
set -eu
cd "${0:A:h}"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
out="$stage/TouchKeys.app/Contents"
mkdir -p "$out/MacOS" .build/cache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
target=arm64-apple-macos27.2
xcrun clang -Os -target "$target" -c Sources/Input.c -o .build/Input.o
xcrun swiftc -Osize -target "$target" -module-cache-path "$CLANG_MODULE_CACHE_PATH" -import-objc-header Sources/Input.h Sources/*.swift .build/Input.o -framework Carbon -o .build/TouchKeys
install -m 755 .build/TouchKeys "$out/MacOS/TouchKeys"
mkdir -p "$out/Resources"
cp Resources/Assets.car Resources/TouchKeys.icns Resources/TouchKeys.icon/Assets/Touches.svg "$out/Resources/"
cp -R Resources/{en,ru}.lproj "$out/Resources/"
cp Info.plist "$out/Info.plist"
# Keep the signing identity fixed across updates so Accessibility can recognize TouchKeys.
signing_cert=2F61A6A20ED9138C89E73773F2F290FC37A5C18B
codesign --force --sign "$signing_cert" "$stage/TouchKeys.app"
codesign --verify --strict -R="identifier \"local.touchkeys.mac\" and certificate leaf = H\"$signing_cert\"" "$stage/TouchKeys.app"
if [[ -d TouchKeys.app ]]; then mv TouchKeys.app "$stage/previous.app"; fi
mv "$stage/TouchKeys.app" TouchKeys.app
