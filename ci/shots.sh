#!/bin/bash
# Builds for the Simulator, runs the unit tests, then launches the app in a few states and screenshots each.
mkdir -p results/shots
SIM=$(xcrun simctl list devices available -j | python3 -c "
import json,sys,re
d=json.load(sys.stdin)['devices']
ios=[(tuple(map(int,re.findall(r'\d+',k.split('iOS-')[1]))),v) for k,v in d.items() if 'iOS-' in k]
ios.sort(reverse=True)
best=None
for _,v in ios:
    for x in v:
        if 'iPhone 17 Pro' in x['name'] and 'Max' not in x['name']: best=best or x['udid']
    if best: break
if not best:
    best=next(x['udid'] for _,v in ios for x in v if 'iPhone' in x['name'])
print(best)")
echo "simulator $SIM" >> results/summary.txt
xcodebuild test -project Chalet.xcodeproj -scheme Chalet -destination "id=$SIM" -derivedDataPath build/sim \
  CODE_SIGNING_ALLOWED=NO > results/test.log 2>&1
tstatus=$?
grep -E "error:|Test Case .*(passed|failed)|XCTAssert|Executed" results/test.log | sort -u | tail -80 > results/tests.txt
if [ -f /tmp/chalet-plan.pdf ]; then cp /tmp/chalet-plan.pdf results/; sips -s format png /tmp/chalet-plan.pdf --out results/plan-page1.png >/dev/null 2>&1; fi
echo "tests exit $tstatus" >> results/summary.txt
APP=$(ls -d build/sim/Build/Products/Debug-iphonesimulator/Chalet.app 2>/dev/null | head -1)
if [ -z "$APP" ]; then echo "no simulator app" >> results/summary.txt; exit 1; fi
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
xcrun simctl install "$SIM" "$APP"
shot() { # name, then launch arguments
  name=$1; shift
  xcrun simctl terminate "$SIM" com.michaelkoonmen.chalet 2>/dev/null
  xcrun simctl launch "$SIM" com.michaelkoonmen.chalet "$@" >/dev/null
  sleep ${WAIT:-14}
  xcrun simctl io "$SIM" screenshot "results/shots/$name.png" >/dev/null 2>&1
  sips -Z 1000 "results/shots/$name.png" >/dev/null 2>&1
}
WAIT=25 shot 1-outside -view outside -sun 15:30
shot 2-plan-main -view planMain -sun 13:00
shot 3-selected-sofa -view planMain -select sofa
shot 4-plan-loft -view planLoft -select desk
shot 5-living -view living -sun 16:00
shot 6-kitchen -view kitchen -sun 10:00
shot 7-loft-room -view loft -sun 14:00
shot 8-night -view outside -sun 19:30
shot 9-add -view planMain -sheet add
shot 10-outlets -view planMain -sheet outlets
shot 11-shop -view planMain -sheet shop
shot 12-sun -view living -sun 15:30 -sunpanel
shot 13-measure -view planMain -measure 1
shot 14-ar -view planMain -select sofa -sheet ar
shot 15-dining -view dining -sun 12:30
shot 16-bed -view bed -sun 11:00
shot 17-patio -view patio -sun 14:00
shot 18-shop-list -view bed -sheet shop
shot 19-walk -walk main -sun 15:00
shot 20-walk-loft -walk loft -sun 15:00
shot 21-fit -view planMain -fit 1
shot 22-fit-loft -view planLoft -fit 1
shot 23-setting -view setting -sun 14:00
shot 24-north -view outside -front north -sun 14:00
shot 25-fitsheet -view planMain -sheet fit
shot 26-night-lamp -view living -sun 20:30
xcrun simctl spawn "$SIM" log show --last 6m --predicate 'subsystem == "com.michaelkoonmen.chalet" OR (process == "Chalet" AND messageType == error)' > results/app-log.txt 2>&1
exit $tstatus
