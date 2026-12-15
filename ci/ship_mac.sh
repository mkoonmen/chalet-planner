#!/bin/bash
# The Mac app to TestFlight: archives the Mac Catalyst build unsigned, then signs it with Apple's cloud signing through
# the API key and uploads it to App Store Connect (the same way ci/ship.sh does the iPhone app).
set -o pipefail
mkdir -p build
KEY=~/private_keys/AuthKey_$ASC_KEY_ID.p8
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
BUILD=$(date -u +%Y%m%d%H%M)
echo "Mac build number $BUILD" >> ship.txt
xcodebuild archive -project Chalet.xcodeproj -scheme Chalet -configuration Release -destination "generic/platform=macOS,variant=Mac Catalyst" \
  -archivePath build/ChaletMac.xcarchive DEVELOPMENT_TEAM=$TEAM_ID CURRENT_PROJECT_VERSION=$BUILD \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > build/archive-mac.log 2>&1
a=$?
grep -E "error:|\*\* ARCHIVE" build/archive-mac.log | sort -u | head -40 >> ship.txt
if [ $a -ne 0 ]; then echo "MAC ARCHIVE FAILED" >> ship.txt; tail -40 build/archive-mac.log >> ship.txt; exit 1; fi
# An unsigned archive carries no entitlements, and the export re-signs with the ones it finds there: sign it ad hoc
# with the Mac entitlements (the app sandbox Apple requires) so the cloud signature keeps them.
APPX=build/ChaletMac.xcarchive/Products/Applications/Chalet.app
codesign --force --sign - --entitlements Chalet/App/Chalet-Mac.entitlements --timestamp=none "$APPX" >> ship.txt 2>&1
codesign -d --entitlements :- "$APPX" 2>/dev/null | grep -c "app-sandbox" | sed 's/^/sandbox entitlement present: /' >> ship.txt
cat > build/ExportOptionsMac.plist <<P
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
xcodebuild -exportArchive -archivePath build/ChaletMac.xcarchive -exportPath build/export-mac -exportOptionsPlist build/ExportOptionsMac.plist \
  "${AUTH[@]}" > build/export-mac.log 2>&1
e=$?
grep -vE "Progress [0-9]+%" build/export-mac.log | tail -40 >> ship.txt
if [ $e -ne 0 ]; then echo "MAC UPLOAD FAILED" >> ship.txt; exit 1; fi
echo "UPLOADED Mac build $BUILD" >> ship.txt
