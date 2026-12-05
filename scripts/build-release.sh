#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
xcodebuild -project ChapterSplit.xcodeproj -scheme ChapterSplit -configuration Release -derivedDataPath .build/Release ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
if [[ -d dist/ChapterSplit.app ]]; then rm -rf dist/ChapterSplit.app; fi
ditto .build/Release/Build/Products/Release/ChapterSplit.app dist/ChapterSplit.app
# Local development signature; no Developer ID identity or notarization is implied.
codesign --force --deep --sign - dist/ChapterSplit.app
lipo dist/ChapterSplit.app/Contents/MacOS/ChapterSplit -verify_arch arm64 x86_64
ditto -c -k --sequesterRsrc --keepParent dist/ChapterSplit.app dist/ChapterSplit-macOS-universal.zip
