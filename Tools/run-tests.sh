#!/bin/bash
# Run MacDown unit tests (macOS).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

XCODEAPP="${XCODEAPP:-/Applications/Xcode16.1.app}"
export DEVELOPER_DIR="$XCODEAPP/Contents/Developer"

echo "Running MacDownTests…"
xcodebuild \
  -workspace MacDown.xcworkspace \
  -scheme MacDown \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  test \
  -only-testing:MacDownTests \
  | tee /tmp/macdown-tests.log \
  | grep -E 'Test Suite|Test Case|Executed|BUILD SUCCEEDED|BUILD FAILED|error:' || true

# Fail the script if the log shows failures or a failed build.
if grep -q 'BUILD FAILED' /tmp/macdown-tests.log; then
  echo "Build failed — see /tmp/macdown-tests.log"
  exit 1
fi
if grep -Eq 'with [1-9][0-9]* failures' /tmp/macdown-tests.log; then
  echo "Tests failed — see /tmp/macdown-tests.log"
  exit 1
fi
if ! grep -q 'Test Suite '\''All tests'\'' passed' /tmp/macdown-tests.log; then
  echo "Could not confirm All tests passed — see /tmp/macdown-tests.log"
  exit 1
fi

echo "All MacDownTests passed."
