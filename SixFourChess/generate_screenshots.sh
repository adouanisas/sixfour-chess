#!/bin/bash
# Capture the complete EN, FR and IT set for one native simulator size.

set -euo pipefail
cd "$(dirname "$0")"
source scripts/screenshot_python.sh

DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPhone 14 Plus,OS=18.5}"
"$PYTHON" scripts/screenshots.py preflight

work="$(mktemp -d "${TMPDIR:-/tmp}/sixfour-capture.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
echo "Running screenshot tests on $DESTINATION"
xcodebuild test \
  -project SixFourChess.xcodeproj \
  -scheme SixFourChessUITests \
  -destination "$DESTINATION" \
  -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY=- \
  -only-testing:SixFourChessAppUITests/ScreenshotTests \
  -resultBundlePath "$work/screenshots.xcresult"

xcrun xcresulttool export attachments \
  --path "$work/screenshots.xcresult" \
  --output-path "$work/attachments"

"$PYTHON" scripts/screenshots.py export "$work/attachments"
