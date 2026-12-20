#!/bin/zsh
set -eu
cd "$(dirname "$0")"

build="$TMPDIR/inout-samples"
echo "Xcode is building a temporary copy of Inout for this sample session."
xcodebuild -project inout.xcodeproj -scheme "inout Samples" -configuration Debug \
    -destination "platform=macOS" -derivedDataPath "$build" -quiet \
    DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual \
    PRODUCT_BUNDLE_IDENTIFIER=com.vigeng.inout.samples build
exec "$build/Build/Products/Debug/inout.app/Contents/MacOS/inout" -inoutSamples -AppleLocale en_IE
