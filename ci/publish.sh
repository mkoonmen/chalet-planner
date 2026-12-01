#!/bin/bash
# Pushes results/ to the ci-results branch (one commit, replaced each time).
# It runs after each stage (compiled, tested, done) so a slow or stuck later stage still leaves results to read.
mkdir -p results
echo "$GITHUB_SHA" > results/source-commit.txt
echo "${1:-done}" > results/stage.txt
echo "${1:-done} $(date -u)" >> results/summary.txt
cp ci-summary.txt results/xcode.txt 2>/dev/null
cd results
rm -rf .git
git init -q
git config user.name "build check"
git config user.email "ci@users.noreply.github.com"
git add -A
git commit -qm "Results for $GITHUB_SHA"
git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:ci-results
