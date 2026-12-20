#!/bin/bash
set -euo pipefail

version=${1:?Supply the release version without the v prefix.}
app=${2:?Supply the path to the universal inout.app.}
dist=${3:?Supply a new output directory.}

number='(0|[1-9][0-9]*)'
if [[ ! "$version" =~ ^$number\.$number\.$number$ || "${app##*/}" != inout.app ]]; then
  echo "The package requires a numeric X.Y.Z version and an inout.app bundle." >&2
  exit 1
fi

plist="$app/Contents/Info.plist"
if [[ "$(plutil -extract CFBundleShortVersionString raw "$plist")" != "$version" ]]; then
  echo "The app version does not match $version." >&2
  exit 1
fi
codesign --verify --strict --all-architectures -R='identifier "com.vigeng.inout"' "$app"
for arch in arm64 x86_64; do
  lipo "$app/Contents/MacOS/inout" -verify_arch "$arch"
done

scripts=$(cd "$(dirname "$0")" && pwd)
mkdir "$dist"
archive="inout-$version-macos-universal.zip"
ditto -c -k --keepParent "$app" "$dist/$archive"
cd "$dist"
shasum -a 256 "$archive" > "$archive.sha256"
checksum=$(cut -d ' ' -f 1 "$archive.sha256")

sed -e "s/@VERSION@/$version/" -e "s/@SHA256@/$checksum/" "$scripts/inout.rb.in" > inout.rb
ruby -c inout.rb
