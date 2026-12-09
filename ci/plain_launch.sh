#!/bin/bash
# Builds the app the way TestFlight gets it (Release), installs it on a fresh Simulator and opens it with no test
# switches at all: the first-run path a person sees (What's new sheet and all). Then opens it a second time.
# Says whether it stayed open, and saves a picture and any crash report. Exit 1 if it didn't stay open.
#   ci/plain_launch.sh [folder for the pictures, default fbres]
# (This cannot see a fault that only a real iPhone has: the Dec 8 2026 launch crash was one of those.)
OUT=${1:-fbres}; mkdir -p "$OUT" build; BAD=0
SIM=$(xcrun simctl list devices available -j | python3 -c "
import json,sys,re
d=json.load(sys.stdin)['devices']
ios=[(tuple(map(int,re.findall(r'\d+',k.split('iOS-')[1]))),v) for k,v in d.items() if 'iOS-' in k]
ios.sort(reverse=True)
print(next(x['udid'] for _,v in ios for x in v if 'iPhone' in x['name']))")
echo "simulator $SIM"
xcodebuild build -project Chalet.xcodeproj -scheme Chalet -configuration Release -destination "id=$SIM" -derivedDataPath build/simrel \
  CODE_SIGNING_ALLOWED=NO > build/simrel.log 2>&1
echo "release build for the Simulator: exit $?"; grep -E "error:" build/simrel.log | head -10
APP=$(ls -d build/simrel/Build/Products/Release-iphonesimulator/Chalet.app 2>/dev/null | head -1)
[ -z "$APP" ] && { echo "no app built"; tail -20 build/simrel.log; exit 1; }
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1
xcrun simctl install "$SIM" "$APP"
rm -f ~/Library/Logs/DiagnosticReports/Chalet* 2>/dev/null
for run in first second; do
  xcrun simctl terminate "$SIM" com.michaelkoonmen.chalet 2>/dev/null
  xcrun simctl launch "$SIM" com.michaelkoonmen.chalet
  for t in 10 25 45 70; do
    sleep $([ $t = 10 ] && echo 10 || echo $((t - prev))); prev=$t
    # (a job that has stopped stays in the list with "-" for its process number, so look for a real one)
    if xcrun simctl spawn "$SIM" launchctl list 2>/dev/null | awk '$3 ~ /com\.michaelkoonmen\.chalet/ && $1 ~ /^[0-9]+$/ { found = 1 } END { exit found ? 0 : 1 }'; then echo "$run launch: still open after ${t}s"; else echo "$run launch: NOT RUNNING after ${t}s"; BAD=1; break; fi
  done
  xcrun simctl io "$SIM" screenshot "$OUT/launch-$run.png" >/dev/null 2>&1; sips -Z 1000 "$OUT/launch-$run.png" >/dev/null 2>&1
done
CR=$(ls -t ~/Library/Logs/DiagnosticReports/Chalet* 2>/dev/null | head -1)
if [ -n "$CR" ]; then BAD=1; echo "crash report: $CR"; python3 - "$CR" <<'PY'
import sys, json
raw = open(sys.argv[1]).read()
try:
    head, body = raw.split('\n', 1); j = json.loads(body)
    print(j.get('exception'), j.get('termination')); print(j.get('asi'))
    imgs = j.get('usedImages', [])
    for th in [t for t in j.get('threads', []) if t.get('triggered')][:1]:
        for f in th.get('frames', [])[:40]:
            print(imgs[f['imageIndex']].get('name', '?') if f.get('imageIndex', -1) < len(imgs) else '?', f.get('symbol', ''), f.get('sourceFile', ''), f.get('sourceLine', ''))
except Exception as e:
    print('unparsed', e); print(raw[:4000])
PY
else echo "no crash report"; fi
exit $BAD
