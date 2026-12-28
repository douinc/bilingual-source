#!/bin/sh
# Builds the app for a connected iPhone. Output: build/dd/Build/Products/Debug-iphoneos/Bilingual.app
set -e
cd "$(dirname "$0")/.."
xcodegen generate >/dev/null
xcodebuild -project Bilingual.xcodeproj -scheme Bilingual -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath build/dd -clonedSourcePackagesDirPath build/spm \
  -allowProvisioningUpdates build 2>&1 | grep -E '^/.*(error|warning):|^error:|BUILD (SUCCEEDED|FAILED)' | sort -u
