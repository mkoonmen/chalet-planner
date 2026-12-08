#!/bin/bash
# Runs the finishing shader inside real RealityKit on this Mac (see ci/fxmac/) and publishes the pictures and the facts it
# found (texture formats, projection) to the fx-results branch.
ROOT="$PWD"; OUT="$ROOT/fx-results"; W=/tmp/fxmac
rm -rf "$W" "$OUT"; mkdir -p "$W/Sources/fxmac" "$OUT"
cp ci/fxmac/Package.swift "$W/"; cp ci/fxmac/main.swift Chalet/Scene/PostFX.swift "$W/Sources/fxmac/"
cd "$W"
swift build -c release 2>&1 | tail -40 > "$OUT/build.txt"
echo "build exit ${PIPESTATUS[0]}" >> "$OUT/build.txt"
if [ -x .build/release/fxmac ]; then .build/release/fxmac "$OUT" > "$OUT/run.txt" 2>&1; echo "run exit $?" >> "$OUT/run.txt"; fi
for f in "$OUT"/*.png; do [ -f "$f" ] && sips -Z 1100 "$f" >/dev/null 2>&1; done
echo "$GITHUB_SHA" > "$OUT/source-commit.txt"
cd "$OUT" && git init -q && git config user.name "fx check" && git config user.email "ci@users.noreply.github.com" \
  && git add -A && git commit -qm "FX results for $GITHUB_SHA" \
  && git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:fx-results
exit 0
