#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null || brew install xcodegen
python3 scripts/icon.py
python3 - <<'PY'
import os, pathlib, re
p=pathlib.Path("project.yml")
s=p.read_text()
s=re.sub(r"(?m)^(\s*CURRENT_PROJECT_VERSION:) .*",lambda m:m.group(1)+" '"+os.getenv("GITHUB_RUN_NUMBER","1")+"'",s)
p.write_text(s)
PY
xcodegen generate
xcodebuild -project AngerSchool.xcodeproj -scheme AngerSchool -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' build
mkdir -p out/Payload
rm -rf out/Payload/AngerSchool.app out/Anger-School.ipa
cp -R build/Build/Products/Release-iphoneos/AngerSchool.app out/Payload/
(cd out && zip -qry Anger-School.ipa Payload)
unzip -t out/Anger-School.ipa
python3 - <<'PY'
import plistlib
p=plistlib.load(open("out/Payload/AngerSchool.app/Info.plist","rb"))
assert p["CFBundleIdentifier"]=="com.angerai.school"
assert p["CFBundleShortVersionString"]=="1.1"
print("Bundle and version verified")
PY
