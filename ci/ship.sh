#!/bin/bash
# Archives the app unsigned, then signs it with Apple's cloud signing through the API key and uploads it to App Store Connect.
set -o pipefail
mkdir -p build
KEY=~/private_keys/AuthKey_$ASC_KEY_ID.p8
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
BUILD=$(date -u +%Y%m%d%H%M)
echo "build number $BUILD" >> ship.txt
xcodebuild archive -project Chalet.xcodeproj -scheme Chalet -configuration Release -destination "generic/platform=iOS" \
  -archivePath build/Chalet.xcarchive DEVELOPMENT_TEAM=$TEAM_ID CURRENT_PROJECT_VERSION=$BUILD \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > build/archive.log 2>&1
# The archive is left unsigned on purpose: signing it here made Xcode create a new development certificate on
# every fresh cloud machine until the Apple account hit its certificate limit. The export step below signs it
# with Apple's cloud-managed distribution certificate instead, which needs no certificate on this machine.
a=$?
grep -E "error:|\*\* ARCHIVE|provisioning|certificate|No profiles|signing" build/archive.log | sort -u | head -60 >> ship.txt
if [ $a -ne 0 ]; then echo "ARCHIVE FAILED" >> ship.txt; tail -40 build/archive.log >> ship.txt; exit 1; fi
cat > build/ExportOptions.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>$TEAM_ID</string>
<key>signingStyle</key><string>automatic</string>
<key>uploadSymbols</key><true/>
</dict></plist>
P
xcodebuild -exportArchive -archivePath build/Chalet.xcarchive -exportPath build/export -exportOptionsPlist build/ExportOptions.plist \
  "${AUTH[@]}" > build/export.log 2>&1
e=$?
grep -vE "Progress [0-9]+%" build/export.log | tail -40 >> ship.txt
if [ $e -ne 0 ]; then echo "UPLOAD FAILED" >> ship.txt; exit 1; fi
echo "UPLOADED build $BUILD" >> ship.txt
