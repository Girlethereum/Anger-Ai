#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null || brew install xcodegen
python3 scripts/icon.py
xcodegen generate
xcodebuild -project AngerAi.xcodeproj -scheme AngerAi -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' build
mkdir -p out/Payload
rm -rf out/Payload/AngerAi.app out/Anger-Ai.ipa
cp -R build/Build/Products/Release-iphoneos/AngerAi.app out/Payload/
(cd out && zip -qry Anger-Ai.ipa Payload)
unzip -t out/Anger-Ai.ipa
