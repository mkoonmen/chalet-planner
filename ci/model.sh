#!/bin/bash
# Fast check of the model code (rules, fit check, rearrange) on Linux: about two minutes instead of a Mac run.
# Builds Chalet/Model (minus the two files that need UIKit/SwiftUI) as a Swift package, runs ChaletTests/ModelTests.swift
# (the layout fuzzer), and publishes the output to the model-results branch.
set -o pipefail
ROOT="$PWD"
PKG=/tmp/chalet-model
OUT="$ROOT/model-results"
rm -rf "$PKG" "$OUT"; mkdir -p "$PKG/Sources/Chalet" "$PKG/Tests/ChaletTests" "$OUT"
for f in Chalet/Model/*.swift; do
  case "$(basename "$f")" in PlannerStore.swift|PlanPDF.swift) ;; *) cp "$f" "$PKG/Sources/Chalet/";; esac
done
cp ChaletTests/ModelTests*.swift "$PKG/Tests/ChaletTests/"
cat > "$PKG/Package.swift" <<'PKGEOF'
// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "ChaletModel",
    targets: [
        .target(name: "Chalet", path: "Sources/Chalet"),
        .testTarget(name: "ChaletTests", dependencies: ["Chalet"], path: "Tests/ChaletTests")
    ]
)
PKGEOF
swift --version 2>&1 | tee "$OUT/swift.txt"
cd "$PKG"
export CHALET_MODEL_DIR="$ROOT/Model" CHALET_OUT="$OUT" CHALET_FUZZ="${CHALET_FUZZ:-120}"
START=$(date +%s)
swift build --build-tests -c release -Xswiftc -enable-testing 2>&1 | tail -60 > "$OUT/build.txt"
BUILD=${PIPESTATUS[0]}
echo "build exit $BUILD after $(( $(date +%s) - START ))s" | tee -a "$OUT/summary.txt"
if [ "$BUILD" = 0 ]; then
  swift test --skip-build --parallel -c release -Xswiftc -enable-testing 2>&1 | tail -400 > "$OUT/tests.txt"
  echo "tests exit ${PIPESTATUS[0]} after $(( $(date +%s) - START ))s" | tee -a "$OUT/summary.txt"
  grep -E "error:|Executed|passed|failed|with [0-9]+ failure" "$OUT/tests.txt" | cut -c1-240 | tail -20 >> "$OUT/summary.txt"
  cat "$OUT"/named.txt "$OUT"/fuzz*.txt 2>/dev/null | grep -E "layouts|time:|^  " >> "$OUT/summary.txt"
fi
cd "$ROOT"
echo "$GITHUB_SHA" > "$OUT/source-commit.txt"
cd "$OUT" && rm -rf .git && git init -q && git config user.name "model check" && git config user.email "ci@users.noreply.github.com" \
  && git add -A && git commit -qm "Model results for $GITHUB_SHA" \
  && git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:model-results
exit 0
