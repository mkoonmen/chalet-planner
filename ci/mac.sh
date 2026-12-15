#!/bin/bash
# The Mac app: builds Chalet with Mac Catalyst (Release), signs it ad hoc (enough to run on Michael's own Mac),
# opens it the way a person would and with test switches for screenshots, and zips it.
# Results (build errors, screenshots, launch report, Chalet-Mac.zip) go to results-mac/, published to mac-results.
set -o pipefail
OUT=results-mac; mkdir -p $OUT/shots build
xcodebuild build -project Chalet.xcodeproj -scheme Chalet -configuration Release \
  -destination 'generic/platform=macOS,variant=Mac Catalyst' -derivedDataPath build/mac \
  CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION=${BUILD_NUMBER:-1} > build/mac.log 2>&1
b=$?
grep -E "error:|warning: .*(deprecated|unavailable)" build/mac.log | sort -u | head -60 > $OUT/errors.txt
echo "build exit $b" > $OUT/summary.txt
APP=build/mac/Build/Products/Release-maccatalyst/Chalet.app
if [ $b -ne 0 ] || [ ! -d "$APP" ]; then tail -40 build/mac.log >> $OUT/errors.txt; exit 1; fi
codesign --force --deep --sign - "$APP" >> $OUT/summary.txt 2>&1
codesign --verify --deep --strict "$APP" >> $OUT/summary.txt 2>&1 && echo "signature ok (ad hoc)" >> $OUT/summary.txt
du -sh "$APP" >> $OUT/summary.txt
BIN="$APP/Contents/MacOS/Chalet"
shot() {   # shot NAME [switches...]
  local name=$1; shift
  pkill -x Chalet 2>/dev/null; sleep 1
  "$BIN" -tipsSeen7 YES -gesturesSeen YES -noglide -camlog "$@" > $OUT/run-$name.log 2>&1 &
  local pid=$!
  sleep ${WAIT:-14}
  if kill -0 $pid 2>/dev/null; then
    osascript -e 'tell application "System Events" to set frontmost of (first process whose unix id is '$pid') to true' >/dev/null 2>&1
    sleep 1
    screencapture -x -o "$OUT/shots/$name.png" 2>>$OUT/summary.txt
    sips -Z 1600 "$OUT/shots/$name.png" >/dev/null 2>&1
    echo "$name: open" >> $OUT/summary.txt
  else
    echo "$name: NOT RUNNING" >> $OUT/summary.txt; tail -20 $OUT/run-$name.log >> $OUT/summary.txt
  fi
}
# first, exactly as a person opens it (no switches at all), twice
pkill -x Chalet 2>/dev/null
# (a window is put back where it was last time: start from nothing, as on a Mac that never ran the app)
rm -rf ~/Library/Containers/com.michaelkoonmen.chalet/Data/Library/Saved\ Application\ State ~/Library/Saved\ Application\ State/com.michaelkoonmen.chalet.savedState 2>/dev/null
open -n "$APP"; sleep 25
pgrep -x Chalet >/dev/null && echo "plain launch: open after 25s" >> $OUT/summary.txt || echo "plain launch: NOT RUNNING" >> $OUT/summary.txt
screencapture -x -o $OUT/shots/0-first-open.png; sips -Z 1600 $OUT/shots/0-first-open.png >/dev/null 2>&1
pkill -x Chalet; sleep 2; open -n "$APP"; sleep 15
pgrep -x Chalet >/dev/null && echo "second launch: open" >> $OUT/summary.txt || echo "second launch: NOT RUNNING" >> $OUT/summary.txt
pkill -x Chalet; sleep 1
WAIT=20 shot 1-whole -view outside -sun 14:00
shot 2-living -view living -sun 13:00
shot 3-sofa-selected -view living -sun 13:00 -select sofa
shot 4-plan -view planMain -sun 13:00
shot 5-loft -view loft -sun 14:00
shot 6-bed -view bed -sun 11:00
shot 7-walk -walk main -sun 13:00
shot 8-add -view living -sheet add
shot 9-movein -view planMain -sheet movein
pkill -x Chalet; sleep 1
# the TestFlight build is sandboxed: open a sandboxed copy too
rm -rf build/sandboxed && mkdir -p build/sandboxed && cp -R "$APP" build/sandboxed/
codesign --force --sign - --entitlements Chalet/App/Chalet-Mac.entitlements build/sandboxed/Chalet.app >> $OUT/summary.txt 2>&1
open -n build/sandboxed/Chalet.app; sleep 25
pgrep -x Chalet >/dev/null && echo "sandboxed launch: open after 25s" >> $OUT/summary.txt || echo "sandboxed launch: NOT RUNNING" >> $OUT/summary.txt
screencapture -x -o $OUT/shots/10-sandboxed.png; sips -Z 1600 $OUT/shots/10-sandboxed.png >/dev/null 2>&1
pkill -x Chalet
for f in ~/Library/Logs/DiagnosticReports/Chalet*; do [ -f "$f" ] && { echo "crash report: $f" >> $OUT/summary.txt; head -c 6000 "$f" > $OUT/crash.txt; }; done
(cd build/mac/Build/Products/Release-maccatalyst && ditto -c -k --sequesterRsrc --keepParent Chalet.app "$OLDPWD/$OUT/Chalet-Mac.zip")
ls -la $OUT/Chalet-Mac.zip >> $OUT/summary.txt
