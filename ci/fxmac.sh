#!/bin/bash
# Runs the finishing shader inside real RealityKit on this Mac (see ci/fxmac/) and publishes the pictures and the facts it
# found (texture formats, projection) to the fx-results branch.
ROOT="$PWD"; OUT="$ROOT/fx-results"; W=/tmp/fxmac
rm -rf "$W" "$OUT"; mkdir -p "$W/Sources/fxmac" "$OUT"
cp ci/fxmac/Package.swift "$W/"
cp ci/fxmac/Harness.swift Chalet/Scene/PostFX.swift Chalet/Scene/MeshLibrary.swift Chalet/Scene/Camera.swift "$W/Sources/fxmac/"
for f in Chalet/Model/*.swift; do
  case "$(basename "$f")" in PlannerStore.swift|PlanPDF.swift) ;; *) cp "$f" "$W/Sources/fxmac/";; esac
done
cd "$W"
swift build -c release 2>&1 | tail -40 > "$OUT/build.txt"
echo "build exit ${PIPESTATUS[0]}" >> "$OUT/build.txt"
# (light levels indoors and outdoors can be given to try others: FX_IN=3.6 FX_OUT=0.9)
if [ -x .build/release/fxmac ]; then .build/release/fxmac "$OUT" "$ROOT/Model" ${FX_IN:-3.2} ${FX_OUT:-0.7} > "$OUT/run.txt" 2>&1; echo "run exit $?" >> "$OUT/run.txt"; fi
echo "$GITHUB_SHA" > "$OUT/source-commit.txt"
cd "$OUT" && git init -q && git config user.name "fx check" && git config user.email "ci@users.noreply.github.com" \
  && git add -A && git commit -qm "FX results for $GITHUB_SHA" \
  && git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:fx-results
exit 0
