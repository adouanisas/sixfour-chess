# Working on SixFour

Follow [CONTRIBUTING.md](CONTRIBUTING.md) and the [architecture guide](documentation/architecture/ARCHITECTURE.md). Keep changes focused. Preserve unrelated work, including untracked files and saved games.

## Sources of truth

**An agent’s conversational memory is never a source of truth.** Use recollections and conversation summaries only to locate evidence.

- Before acting or reporting a result, verify the relevant facts against the current files, Git history, test results for the exact revision or live service status.
- Verify authorization against the user’s explicit instructions and any applicable mandate. Never infer approval from memory.
- If evidence is missing or conflicting, state what remains uncertain and pause only the actions that depend on it.

## Code and regression coverage

- Work under [SixFourChess/SixFourChess/Sources](SixFourChess/SixFourChess/Sources/). SwiftUI views observe `AppReduxStore` on `@MainActor` and dispatch typed actions. Keep reducers deterministic, put effects in middleware and keep chess rules in `Engine`.
- Use Swift 6 with strict concurrency. Respect actor isolation for AI and model inference. Preserve the iOS 17 deployment target and guard newer APIs with availability checks.
- Add regression tests for changed behavior and update the relevant documentation. For UI changes, check localization and [VoiceOver](documentation/accessibility/VOICEOVER_TIMING.md). For persistence changes, verify that existing SwiftData games still load.

## Local checks

Run from the repository root with Xcode 27+ and both iOS SDKs at 27+. The unit test target requires iOS 26+. Use `xcrun simctl list devices available` and set `UDID` to a dedicated iPhone simulator on iOS 27+ for CI parity.

```bash
project=SixFourChess/SixFourChess.xcodeproj
destination="platform=iOS Simulator,id=${UDID:?Set UDID first}"
xcodebuild build -project "$project" -scheme "SixFourChess Dev" -configuration "Release Dev" \
  -destination "$destination" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
xcodebuild build -project "$project" -scheme "SixFourChess Prod" -configuration "Release Prod" \
  -destination "$destination" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
xcodebuild test -project "$project" -scheme SixFourChessTests \
  -destination "$destination" -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
xcodebuild test -project "$project" -scheme SixFourChessUITests \
  -destination "$destination" -parallel-testing-enabled NO CODE_SIGN_IDENTITY=-
```

The last command runs the full UI suite. To reproduce [GitHub Actions](.github/workflows/ci.yml), use its [environment selector](SixFourChess/scripts/select-ci-environment.sh) with `jq`, Ruby 3.3 and the bundled gems. Keep the same iPhone booted for both steps. With the destination above, the CI subset is

```bash
xcrun simctl bootstatus "$UDID" -b
SCAN_PARALLEL_TESTING=false bundle exec fastlane ios ci_unit_tests \
  scheme:SixFourChessTests "destination:$destination"
xcrun simctl bootstatus "$UDID" -b
xcodebuild test -project "$project" -scheme SixFourChessUITests \
  -destination "$destination" -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- \
  -only-testing:SixFourChessAppUITests/SixFourChessAppUITests/testNewGameConfirmation \
  -only-testing:SixFourChessAppUITests/SixFourChessAppUITests/testPlaySuggestedCastleWithAndWithoutSelectingKing \
  -only-testing:SixFourChessAppUITests/ScreenshotTests/testSettings \
  -only-testing:SixFourChessAppUITests/ScreenshotTests/testGuidedReplay
```

Use the [screenshot guide](documentation/product/SCREENSHOTS.md) for capture and validation. Keep one writer per output directory. Record the revision, environment, actual results and skipped checks. Distinguish simulator tests from signed device tests.

## Collaboration and privacy

- Keep commits scoped to one logical change. Explain the change, verification and risks in the PR. Include sanitized screenshots for UI changes. CI runs on PRs targeting `main` and pushes to `main`. Preserve required checks and report failures.
- Keep games local. Releases through 2.4 could send board positions to cloud providers in Master mode; 2.5.0 computes every difficulty on device. Respect consent for debug usage logs and preserve [versioned privacy policies](docs/README.md#privacy-policies) on the support site. Keep only the policy links in the app repository. Follow [SECURITY.md](SECURITY.md) for private disclosure.
- Keep local signing settings in the ignored `Signing.local.xcconfig`. Never request secrets in chat or publish signing details, personal information or sensitive logs.
- Check the current human authorization, technical access and automatic side effects before any external change. Never expand permissions or bypass protections. Xcode Cloud uses [build hooks](SixFourChess/ci_scripts/). Workflow examples in the repository do not establish live settings.
- These instructions grant no release authority. Follow the specific mandate for any release work. The owner retains final readiness decisions, contracts and legal commitments.

## Release Persistent State

Private release documents are stored outside the Git repository:

~/Library/Application Support/ios-release/SixFour/<version>/

When resuming a release, locate and read the applicable
release-mandate.md, plan.md, and handoff.md.

Do not assume that the latest version is the active release.
Ask the developer if the active release is ambiguous.
