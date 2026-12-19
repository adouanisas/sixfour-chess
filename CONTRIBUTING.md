# Contributing to SixFour

Thank you for your interest in this project.

## Prerequisites

- Xcode 27 or later with Swift 6 and the iOS and Simulator SDKs at version 27 or later. The iOS 27 toolbar uses SDK symbols guarded by availability checks.
- An iPhone simulator with iOS 27 for the full CI checks. The app supports iOS 17 and later. The unit test host requires iOS 26 or later.
- Python 3.9+ and Xcode’s bundled swift-format for the [Swift checks](#swift-formatting-and-lint)

## Getting started

```bash
git clone https://github.com/adouanisas/sixfour-chess.git
cd sixfour-chess
```

Open `SixFourChess/SixFourChess.xcodeproj` and select the `SixFourChess Dev` scheme to run the app.

### Signing for a physical device or archive

Copy `SixFourChess/Configurations/Signing.local.xcconfig.example` to `Signing.local.xcconfig`, then replace the placeholders with your own Apple team and (when needed) provisioning profile. The local file is ignored by Git; never commit signing identifiers or profile names.

## Development

- Keep changes small and scoped.
- Add tests when user-visible behavior changes.
- Follow existing patterns: Swift Concurrency, Redux/MVI architecture, Swift naming conventions.
- Update documentation when behavior changes.

## Swift formatting and lint

Use Xcode's [swift-format](https://github.com/swiftlang/swift-format) with the shared
[configuration](.swift-format). No editor plugin or build phase is required.
Run from the repository root with Python 3.9+ and Git.

```bash
python3 SixFourChess/scripts/lint.py           # check local changes against HEAD
python3 SixFourChess/scripts/lint.py --preview # show a formatting diff
python3 SixFourChess/scripts/lint.py --fix     # apply formatting locally
python3 SixFourChess/scripts/lint.py           # check again before staging
```

The check covers staged and unstaged changes together, including new non-ignored
Swift files. New and renamed files relative to the selected base are checked and
formatted in full, including import sorting, even after staging. For existing
files, formatting and warnings are limited to edited lines. Syntax errors in a
selected file always fail.
Review the diff and stage changes again after `--fix`, which leaves the Git
index untouched. Some findings such as forced
unwraps, casts and `try!` need a manual fix. If a formatting edit would extend
outside the selected lines, the script stops for manual review.

Use `--base <commit>` to include committed work. For a branch, use
`python3 SixFourChess/scripts/lint.py --base "$(git merge-base HEAD origin/main)"`
with an up-to-date base. Use the same base with `--preview` or `--fix`.
The read-only `--all` audit checks every tracked and non-ignored untracked Swift
file, including unchanged lines, and exits nonzero on any finding. Use it to
reproduce the full-project CI gate locally.

The `swift-lint` CI job runs `--all` on every PR and push to `main`; any finding
fails the job. CI never passes `--fix` or writes source files, so autofixing stays
an explicit local action. Compare `xcrun swift-format --version` with the job log
if diagnostics differ between Xcode versions. Run the tooling tests with
`python3 SixFourChess/scripts/test_lint.py`.

## Build / tests

From the repository root, use `xcrun simctl list devices available` to choose an iPhone simulator. Set `UDID` to its identifier. These commands exercise the unit suite, new game confirmation and Settings navigation without a signing team.

```bash
project=SixFourChess/SixFourChess.xcodeproj
destination="platform=iOS Simulator,id=$UDID"
xcodebuild test -project "$project" -scheme SixFourChessTests \
  -destination "$destination" -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
xcodebuild test -project "$project" -scheme SixFourChessUITests \
  -destination "$destination" -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- \
  -only-testing:SixFourChessAppUITests/SixFourChessAppUITests/testNewGameConfirmation \
  -only-testing:SixFourChessAppUITests/ScreenshotTests/testSettings
```

Omit both `-only-testing` arguments for the full UI suite. Unit tests and UI scenarios use in-memory storage for game data and preferences. Launch tests pass `--isolated-storage` to retain normal startup behavior. Use a dedicated simulator for repeatable results. See the [screenshot guide](documentation/product/SCREENSHOTS.md) for the separate iOS 18.5 capture workflow.

GitHub Actions uses `SixFourChess/scripts/select-ci-environment.sh` to check Xcode, both SDKs and the installed runtimes. It requires `jq`. For Xcode Cloud, select Xcode 27 or later in the workflow. [Apple's build hooks](https://developer.apple.com/documentation/xcode/writing-custom-build-scripts) live in `SixFourChess/ci_scripts/`. The files under `SixFourChess/.xcode-cloud/workflows/` are reference templates. The current app target has Mac Catalyst disabled.

If Xcode reports that `lldb-rpc-server` exited, check the app's crash report and whether the simulator runtime is still available. Once the runtime is available, relaunch the same simulator and run the Dev scheme normally to check recovery. Preserve the simulator and its saved games while investigating.

## Commits

- Use clear and informative commit messages (for example: `feat: add handcrafted piece icon variants`).
- Keep each commit focused on a single logical change when possible.

## Pull requests

- Provide a clear description: what changed, why, and how to verify.
- Add screenshots when UI is impacted.
- List constraints, risks, and recommended follow-ups.
