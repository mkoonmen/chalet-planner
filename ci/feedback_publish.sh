#!/bin/bash
# Pushes fbres/ to the feedback-results branch (one commit, replaced each time).
mkdir -p fbres
echo "$GITHUB_SHA" > fbres/source-commit.txt
echo "${1:-done}" > fbres/stage.txt
cd fbres && rm -rf .git && git init -q && git config user.name "crash reports" && git config user.email "ci@users.noreply.github.com" \
  && git add -A && git commit -qm "Crash reports read at $GITHUB_SHA" \
  && git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:feedback-results
cd ..
