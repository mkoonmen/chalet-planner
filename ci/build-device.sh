#!/bin/bash
# Compiles everything (AR code included) for a real iPhone, without signing.
mkdir -p results
xcodebuild build -project Chalet.xcodeproj -scheme Chalet -destination 'generic/platform=iOS' \
  -derivedDataPath build/device CODE_SIGNING_ALLOWED=NO > results/build-device.log 2>&1
status=$?
grep -E "error:|warning: .*(deprecated|will never|never used|unused)" results/build-device.log | sort -u | head -300 > results/device-errors.txt
echo "device build exit $status" >> results/summary.txt
tail -5 results/build-device.log >> results/summary.txt
exit $status
