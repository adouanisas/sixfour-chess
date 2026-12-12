# App Store Screenshots

The screenshot suite captures five screens in English (`en_US`), French (`fr_FR`) and Italian (`it_IT`). It uses an iPhone 14 Plus simulator running iOS 18.5 for the 6.5-inch App Store format.

## Quick Start

Make sure the iPhone 14 Plus simulator and the iOS 18.5 runtime are installed. Run the following commands from the repository root.

```bash
cd SixFourChess
./generate_screenshots.sh
```

The script replaces `screenshots.xcresult` and checks all 15 attachments before updating the PNGs in `screenshots_export/`, such as `fr_02_HintSystem.png`. To select a specific simulator, use `DESTINATION="platform=iOS Simulator,id=$UDID" ./generate_screenshots.sh`.

For store compositions, run the following command from the same directory with Python 3, Pillow and the SF Pro Display Bold, Text Medium and Text Semibold fonts installed in `/Library/Fonts/`.

```bash
./compose_store_screenshots.sh
```

The composition script writes 1284 × 2778 PNGs to `screenshots_store_ready/<language>/`.

## Captured Screens

| File suffix | Scenario | Screen |
| --- | --- | --- |
| `01_GameBoard` | `board` | Game in progress against the AI |
| `02_HintSystem` | `hint` | White can castle kingside (O-O) |
| `03_Settings` | `settings` | Game preferences |
| `04_PlayedGames` | `history` | Saved games |
| `05_Replay` | `replay` | Replay after two moves |

## Hint localization

The `hint` scenario selects legal kingside castling from the restored position. The sheet uses the app's translations for the suggested move, the explanation heading and both reasons. Before saving each screenshot, `testHintSystem` checks that the localized move and the first reason are visible.

To verify just the three hint screenshots, run the command below from `SixFourChess/`. The images are available as attachments in the Xcode test report.

```bash
xcodebuild test \
  -project SixFourChess.xcodeproj \
  -scheme SixFourChessUITests \
  -destination "platform=iOS Simulator,name=iPhone 14 Plus,OS=18.5" \
  -only-testing:SixFourChessAppUITests/ScreenshotTests/testHintSystem
```

## Test hooks

The tests in `SixFourChessUITests/ScreenshotTests.swift` pass `--uitesting` to skip the splash and consent screens and use in-memory storage. The `--screenshot-scenario <name>` argument selects the game state. Each launch sets `-AppleLanguages` and `-AppleLocale` for one locale.

## Manual export

Run these commands from `SixFourChess/` with fresh output paths. The generation script also renames exported attachments for the composition step.

```bash
xcodebuild test \
  -project SixFourChess.xcodeproj \
  -scheme SixFourChessUITests \
  -destination "platform=iOS Simulator,name=iPhone 14 Plus,OS=18.5" \
  -only-testing:SixFourChessAppUITests/ScreenshotTests \
  -resultBundlePath ./screenshots.xcresult

xcrun xcresulttool export attachments \
  --path screenshots.xcresult \
  --output-path screenshots_export
```

