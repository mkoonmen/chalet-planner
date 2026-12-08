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
  -test-timeouts-enabled YES -default-test-execution-time-allowance 120 -maximum-test-execution-time-allowance 240 \
  CODE_SIGNING_ALLOWED=NO > results/test.log 2>&1
tstatus=$?
grep -E "error:|Test Case .*(passed|failed)|XCTAssert|Executed" results/test.log | sort -u | tail -80 > results/tests.txt
if [ -f /tmp/chalet-rearrange.txt ]; then cp /tmp/chalet-rearrange.txt results/rearrange.txt; fi
if [ -f /tmp/chalet-open.txt ]; then cp /tmp/chalet-open.txt results/open.txt; fi
if [ -f /tmp/chalet-fit.txt ]; then cp /tmp/chalet-fit.txt results/fit.txt; fi
if [ -f /tmp/chalet-plan.pdf ]; then cp /tmp/chalet-plan.pdf results/; sips -s format png /tmp/chalet-plan.pdf --out results/plan-page1.png >/dev/null 2>&1; fi
echo "tests exit $tstatus" >> results/summary.txt
(ci/publish.sh tested) >/dev/null 2>&1
APP=$(ls -d build/sim/Build/Products/Debug-iphonesimulator/Chalet.app 2>/dev/null | head -1)
if [ -z "$APP" ]; then echo "no simulator app" >> results/summary.txt; exit 1; fi
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
xcrun simctl install "$SIM" "$APP"
shot() { # name, then launch arguments
  name=$1; shift
  xcrun simctl terminate "$SIM" com.michaelkoonmen.chalet 2>/dev/null
  xcrun simctl launch "$SIM" com.michaelkoonmen.chalet -tipsSeen5 YES -gesturesSeen ${HINTS:-YES} "$@" >/dev/null
  sleep ${WAIT:-14}
  xcrun simctl io "$SIM" screenshot "results/shots/$name.png" >/dev/null 2>&1
  sips -Z ${SIZE:-1000} "results/shots/$name.png" >/dev/null 2>&1
}
# How it looks, first and larger (published early as stage "shots1"): the rooms with the finishing pass, the occlusion on
# its own, and one room without the pass to compare
SIZE=1500
# (the plain ones first, with the finishing pass off from the very start, so they exist whatever the pass does)
WAIT=25 shot P1-living -reset -softShadingOff YES -view living -sun 13:00
shot P4-dining -softShadingOff YES -view dining -sun 12:30
shot P5-kitchen -softShadingOff YES -view kitchen -sun 10:00
shot P6-loft -softShadingOff YES -view loft -sun 14:00
shot P7-bed -softShadingOff YES -view bed -sun 11:00
shot P8-table -softShadingOff YES -view dining -sun 12:30 -cam 128,58,112,74,26,66
shot P9-outside -softShadingOff YES -view outside -sun 15:30
shot P10-plan -softShadingOff YES -view planMain -sun 13:00
shot P12-sofa -softShadingOff YES -view living -sun 15:00 -cam 150,62,200,40,24,150
shot L1-living -view living -sun 13:00
shot L2-living-ao -view living -sun 13:00 -fx ao
shot L4-dining -view dining -sun 12:30
shot L5-kitchen -view kitchen -sun 10:00
shot L6-loft -view loft -sun 14:00
shot L7-bed -view bed -sun 11:00
shot L9-outside -view outside -sun 15:30
shot L10-plan -view planMain -sun 13:00
shot L11-night -view living -sun 20:30
# if the app went down in any of those, the top of the newest crash report says where
CR=$(ls -t ~/Library/Logs/DiagnosticReports/Chalet* 2>/dev/null | head -1)
if [ -n "$CR" ]; then python3 - "$CR" > results/crash.txt 2>/dev/null <<'PYEOF'
import sys, json
raw = open(sys.argv[1]).read()
print(sys.argv[1])
try:
    head, body = raw.split('\n', 1)
    j = json.loads(body)
    print(j.get('exception'), j.get('termination'))
    t = [th for th in j.get('threads', []) if th.get('triggered')]
    imgs = j.get('usedImages', [])
    for th in t[:1]:
        for f in th.get('frames', [])[:28]:
            print(imgs[f['imageIndex']].get('name', '?') if f.get('imageIndex', -1) < len(imgs) else '?', f.get('symbol', ''), f.get('sourceFile', ''), f.get('sourceLine', ''))
    print(j.get('asi'))
except Exception as e:
    print('unparsed', e); print(raw[:5000])
PYEOF
fi
(ci/publish.sh shots1) >/dev/null 2>&1
SIZE=1000
WAIT=25 shot 1-outside -reset -view outside -sun 15:30
shot 6-living -view living -sun 16:00
# Rearrange first (published early as stage "shots1"): the Dec 7 screenshot layout, pressed, then Next; then the move-in plan
WAIT=25 shot 30a-mess-3d -reset -start screenshot -view living -sun 15:00
shot 30b-mess-plan -view planMain
WAIT=30 shot 30c-mess-pressed -press main -view planMain
shot 30d-mess-pressed-3d -view living -sun 15:00
WAIT=30 shot 30e-mess-next -press main -view planMain
WAIT=30 shot 30f-mess-loft -press loft -view planLoft
WAIT=30 shot 23n-pressed-main -reset -press main -view planMain
WAIT=30 shot 23o-pressed-next -press main -view planMain
shot 23o2-pressed-next-3d -view dining -sun 12:30
WAIT=30 shot 23p-pressed-loft -reset -press loft -view planLoft
shot 23p1-pressed-loft-3d -view loft -sun 14:00
WAIT=30 shot 23p2-pressed-loft-again -press loft -view planLoft
(ci/publish.sh shots2) >/dev/null 2>&1
WAIT=20 shot 0-reset -reset -view planMain
shot 2-plan-main -view planMain -sun 13:00
shot 3-selected-table -view planMain -select table
shot 4-plan-loft -view planLoft -sun 13:00
shot 5-selected-desk -view planLoft -select desk
shot 7-kitchen -view kitchen -sun 10:00
shot 8-loft-room -view loft -sun 14:00
shot 9-night -view outside -sun 19:30
shot 10-dining -view dining -sun 12:30
shot 11-bed -view bed -sun 11:00
shot 12-close-sofa -view living -sun 15:00
shot 12a-outside-close -view outside -sun 15:00 -cam 380,90,520,120,60,240
shot 12b-plants -view living -sun 15:00 -cam 120,70,150,170,30,215
shot 12c-woods -view outside -sun 15:00 -cam 300,60,900,-200,150,2200 -cam 112,52,214,34,20,172
shot 12d-row-street -view outside -sun 14:00 -cam -900,66,1500,300,110,150
shot 12e-row-end -view outside -sun 14:00 -cam -2300,80,1100,-1450,110,-100
shot 12f-row-air -view outside -sun 14:00 -cam -1500,1500,2300,105,0,-150
shot 13-close-table -view dining -sun 12:30 -cam 128,58,112,74,26,66
shot 14-close-bed -view bed -sun 11:00 -cam 118,150,118,60,112,48
shot 15-close-floor -view living -sun 14:00 -cam 150,30,150,120,0,190
shot 16-walk -walk main -sun 15:00
shot 17-fit -view planMain -fit 1
shot 18-fit-loft -view planLoft -fit 1
shot 19-fitsheet -view planMain -sheet fit
shot 20-setting -view setting -sun 14:00
shot 20a-setting-south -view setting -sun 14:00 -front south
shot 21-night-lamp -view living -sun 20:30
shot 22-tips -view planMain -sheet tips
shot 23-shop -view planMain -sheet shop
HINTS=NO shot 23a-hints -view living -sun 15:00
shot 23b-pieces -view planMain -sheet pieces
shot 23h-movein -view planMain -sheet movein
shot 23i-room-labels-loft -view planLoft -sun 13:00
shot 23j-tv-selected -view planMain -select tv
shot 23c-ideas -view planMain -sheet layouts
shot 23d-idea-both-main -idea both -view planMain
shot 23e-idea-both-loft -view planLoft
shot 23f-idea-loft-3d -view loft -sun 14:00
WAIT=25 shot 23g-reset -reset -view planMain
WAIT=30 shot 23k-rearranged-main -rearrange main -view planMain
WAIT=25 shot 23l-rearranged-loft -reset -rearrange loft -view planLoft
WAIT=30 shot 23q-pressed-from-both -reset -start both -press main -view planMain
WAIT=30 shot 23r-pressed-from-messy -reset -start messy -press main -view planMain
WAIT=25 shot 23m-back -reset -view living -sun 15:00
# one-tap fixes: the layout is saved, so the shots after this one show the fixed room
WAIT=45 shot 24-fixed-sheet -fixall -view planMain -sheet fit
shot 25-fixed-plan -view planMain
shot 26-fixed-plan-loft -view planLoft
shot 27-fixed-fit -view planMain -fit 1
shot 28-fixed-living -view living -sun 16:00
shot 29-fixed-selected-palm -view planMain -select palm
xcrun simctl spawn "$SIM" log show --last 14m --predicate 'subsystem == "com.michaelkoonmen.chalet" OR (process == "Chalet" AND messageType == error)' > results/app-log.txt 2>&1
exit $tstatus
