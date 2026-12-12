#!/bin/bash
#
# generate_screenshots.sh
# Generates App Store screenshots for SixFour Chess (EN, FR, IT)
#
# Prerequisite: iPhone 14 Plus simulator must exist.
# To create it (one-time):
#   xcrun simctl create "iPhone 14 Plus" \
#     com.apple.CoreSimulator.SimDeviceType.iPhone-14-Plus \
#     com.apple.CoreSimulator.SimRuntime.iOS-18-5
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

SCHEME="SixFourChessUITests"
DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPhone 14 Plus,OS=18.5}"
TEST_TARGET="SixFourChessAppUITests/ScreenshotTests"
RESULT_BUNDLE="screenshots.xcresult"
EXPORT_DIR="screenshots_export"

echo "=== SixFour Chess — App Store Screenshots ==="
echo ""

# 1. Clean previous results
echo "[1/4] Cleaning previous results..."
rm -rf "$RESULT_BUNDLE"

# 2. Run UI tests
echo "[2/4] Running screenshot tests on $DESTINATION..."
echo "       This takes ~3 minutes."
echo ""
if ! xcodebuild test \
  -project SixFourChess.xcodeproj \
  -scheme "$SCHEME" \
  -destination "$DESTINATION" \
  -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY=- \
  -only-testing:"$TEST_TARGET" \
  -resultBundlePath "./$RESULT_BUNDLE" \
  2>&1 | tee /tmp/sixfour_screenshots.log; then
  echo ""
  echo "Screenshot tests failed. Full log: /tmp/sixfour_screenshots.log"
  exit 1
fi

echo ""

# 3. Export attachments
echo "[3/4] Exporting screenshots..."
TEMP_EXPORT="$(mktemp -d)"
trap 'rm -rf "$TEMP_EXPORT"' EXIT
xcrun xcresulttool export attachments \
  --path "$RESULT_BUNDLE" \
  --output-path "$TEMP_EXPORT" \
  > /dev/null 2>&1

# 4. Rename files to clean names
echo "[4/4] Renaming files..."
python3 - "$TEMP_EXPORT" "$EXPORT_DIR" <<'PY'
import json, shutil, sys
from pathlib import Path

source, output = map(Path, sys.argv[1:])
screens = ("01_GameBoard", "02_HintSystem", "03_Settings", "04_PlayedGames", "05_Replay")
expected = {f"{lang}_{screen}" for lang in ("en", "fr", "it") for screen in screens}
captures = {}
for test in json.loads((source / "manifest.json").read_text()):
    for item in test.get("attachments", []):
        name = item["suggestedHumanReadableName"].split("_0_")[0].removesuffix(".png")
        path = source / item["exportedFileName"]
        if name in expected and path.is_file():
            captures[name] = path
if missing := expected.difference(captures):
    raise SystemExit(f"Missing screenshots: {sorted(missing)}")
output.mkdir(exist_ok=True)
for name, path in captures.items():
    shutil.copyfile(path, output / f"{name}.png")
PY

# Summary
echo ""
echo "=== Done! 15 screenshots generated ==="
echo ""
echo "Output: $SCRIPT_DIR/$EXPORT_DIR/"
echo ""
ls -1 "$EXPORT_DIR"/*.png | while read f; do
  dims=$(sips -g pixelWidth -g pixelHeight "$f" 2>/dev/null | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w"x"h}')
  echo "  $(basename "$f")  ($dims)"
done
echo ""
echo "Upload these to App Store Connect under the 6.5\" display category."
