# App Store screenshots

Each set contains the same five scenes in English (`en_US`), French (`fr_FR`) and Italian (`it_IT`). Capture and compose each simulator size separately.

## Setup

Start in the repository root. Both scripts need Python and Pillow. The following example uses Python 3.12. To compose the marketing frames, install `SF-Pro-Display-Bold.otf`, `SF-Pro-Text-Medium.otf` and `SF-Pro-Text-Semibold.otf` in `/Library/Fonts/`.

```bash
cd SixFourChess
python3 -m venv .venv
.venv/bin/python -m pip install Pillow==13.0.0
export PYTHON="$PWD/.venv/bin/python"
"$PYTHON" scripts/screenshots.py preflight
```

You can also set `PYTHON` to an existing interpreter with Pillow. The wrappers look for `PYTHON`, then `.venv/bin/python`, then `python3` on your path. Preflight prints the interpreter, Pillow version, dimensions and output root. Keep the environment out of source control.

## Capture and compose

Use the following commands in `SixFourChess/` with Xcode and an installed simulator. The default destination is an iPhone 14 Plus on iOS 18.5. To select a different installed runtime, run `xcrun simctl list devices available` and set `DESTINATION="platform=iOS Simulator,id=$UDID"` for the capture command.

```bash
./generate_screenshots.sh &&
  ./compose_store_screenshots.sh &&
  "$PYTHON" scripts/screenshots.py validate
```

| `SCREENSHOT_SIZE` | Native portrait pixels | Default output root under `SixFourChess/` |
| --- | --- | --- |
| `1284x2778` (default) | 1284 × 2778 | `.` |
| `1206x2622` | 1206 × 2622 | `screenshots_1206x2622/` |
| `1179x2556` | 1179 × 2556 | `screenshots_1179x2556/` |

For a Dynamic Island set, select an iPhone simulator with the matching native dimensions. In this example `UDID` identifies the 1206 × 2622 simulator. The optional `SCREENSHOT_ROOT` overrides the output root. Use a separate directory per profile and keep the same settings for all three commands.

```bash
(
  export SCREENSHOT_SIZE=1206x2622
  export SCREENSHOT_ROOT="$PWD/screenshots_$SCREENSHOT_SIZE"
  export DESTINATION="platform=iOS Simulator,id=$UDID"
  ./generate_screenshots.sh &&
    ./compose_store_screenshots.sh &&
    "$PYTHON" scripts/screenshots.py validate
)
```

Capture uses a fresh temporary Xcode result bundle and attachment export on each run. It preserves the native PNGs in `screenshots_export/` under the selected root, for example `fr_02_HintSystem.png`. Composition fits each capture inside a localized frame at the same canvas dimensions and writes opaque RGB PNGs such as `screenshots_store_ready/fr/fr_02_HintSystem_store.png`. A mismatched simulator size stops the run before publication.

Each step stages and checks its entire set before replacing its own output directory. Preflight checks both output directories for images from a different size profile. The scripts recheck the destination before switching directories, including when you set a custom `SCREENSHOT_ROOT`. Unexpected files or symlinks block replacement. Keep personal files outside the generated directories and run only one sequence per output root at a time.

## Captured screens

| File suffix | Scenario | Screen |
| --- | --- | --- |
| `01_GameBoard` | `board` | Game in progress against the AI |
| `02_HintSystem` | `hint` | White can castle kingside (O-O) |
| `03_Settings` | `settings` | Game preferences |
| `04_PlayedGames` | `history` | Finished games with wins for each side and a draw |
| `05_Replay` | `replay` | Guided replay at move 11 of 13, `Bxf7+`, with the localized explanation |

The tests in `SixFourChessUITests/ScreenshotTests.swift` pass `--uitesting` to skip splash and consent screens and use in-memory storage. The `--screenshot-scenario <name>` argument selects the game state. Each launch sets `-AppleLanguages` and `-AppleLocale`. The hint test checks the localized move and the first reason before saving the attachment.

The replay capture opens Key moments and jumps to the check on move 11. It verifies the notation, progress and localized explanation before taking the image. The separate `testGuidedReplay` regression runs in CI without creating a Store image. It checks both entries, dismissal, the jump, the black king’s reply on e7, checkmate and backward navigation. Keep the replay image fifth in each language.

For an accessibility check, increase the text size on a test device, open the list, cancel and reopen it. Select the same entry twice. Verify that the explanation scrolls into view, the controls stay reachable and VoiceOver reads the explanation once. Check that the next move clears it. Record the device, OS, language and text size.

Run `testSettings`, `testPlayedGamesHistory`, `testReplay` and `testGuidedReplay` at both the default and maximum Dynamic Type sizes on a dedicated simulator. At accessibility sizes the tests scroll to reveal the history link and game results. In each language, replay checks the result and advances twice to verify the second move before jumping to move 11. At accessibility sizes it checks the start of the explanation and the forward control before scrolling back to the counter. Both the counter and explanation must still be reachable together. Restore the original text size after testing. Keep these diagnostic attachments separate from Store captures.

## Verification without Xcode

The following commands exercise the safeguards in temporary directories and check the existing raw and Store sets. Validation checks exact names, dimensions, PNG integrity, duplicate pixels and Store opacity. It also renders each composition again in memory and compares the RGB pixels with the corresponding Store PNG. Use the same SF Pro fonts and Python/Pillow environment for composition and validation. This check requires no sidecar files or embedded metadata.

After a failed composition, the previous Store set remains available. Validation rejects it if the current captures or template produce different pixels. Rerun composition and validation before uploading, then review each localized scene visually.

```bash
"$PYTHON" scripts/test_screenshots.py
"$PYTHON" scripts/screenshots.py validate
```

The Python checks were exercised on Python 3.12 with Pillow 10.4.0 and 13.0.0. To reuse an existing full Xcode result bundle, export it into a fresh temporary directory and run the same importer as the capture script.

```bash
work="$(mktemp -d)"
xcrun xcresulttool export attachments \
  --path screenshots.xcresult \
  --output-path "$work/attachments" &&
  "$PYTHON" scripts/screenshots.py export "$work/attachments" &&
  ./compose_store_screenshots.sh &&
  "$PYTHON" scripts/screenshots.py validate
```

To inspect just the three hint screenshots, run the focused test and view its Xcode report.

```bash
xcodebuild test \
  -project SixFourChess.xcodeproj \
  -scheme SixFourChessUITests \
  -destination "platform=iOS Simulator,name=iPhone 14 Plus,OS=18.5" \
  -parallel-testing-enabled NO \
  CODE_SIGN_IDENTITY=- \
  -only-testing:SixFourChessAppUITests/ScreenshotTests/testHintSystem
```

## Settings and historical archives in 2.5.0

For `testSettings`, verify that exactly four difficulty levels are selectable in English, French and Italian, with Expert as the maximum and no Master or cloud-analysis wording. Check the same labels at standard and maximum text sizes, including VoiceOver navigation.

Keep the separate `tactics` fixture as a pre-2.5 Master archive. It must retain its historical label and replay offline; do not migrate this finished record to Expert. Distinguish this archive check from the active-game migration tests.

## Tactical replay in 2.4

Keep the five Store scenes in their existing order. The fifth scene shows the recorded checking capture. The separate `testTactics` exercise uses an abandoned Master archive with the moves `f3 e5 g4 Nc6`. Run it in English, French and Italian at standard and maximum text sizes alongside the replay checks.

Open Key moments, choose Analyze this game, and open the tactical summary. Follow the black missed mate to move 4. Compare the recorded knight move to c6 with the queen move to h4. The knight should remain on b8 in the alternative. Switch repeatedly, dismiss, then step back to move 3. Check that the warning describes a possible black reply. With VoiceOver enabled, confirm that the selected line, piece and squares are spoken and that returning to replay does not repeat the explanation.

On an older or incomplete archive, check the warning and partial coverage. Leave a long analysis in progress and open another game. Verify that no result transfers. Repeat with an archived Master game offline on a signed device before claiming device coverage.
