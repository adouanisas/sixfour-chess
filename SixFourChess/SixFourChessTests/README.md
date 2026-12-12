# Unit Test Documentation

This target uses **Swift Testing** (not XCTest).

## Why Swift Testing

- Modern syntax (`@Test`, `#expect`)
- Native async support
- Better compiler/runtime diagnostics in modern Xcode

## Test Organization

```
SixFourChessTests/
├── Engine/          Chess rules and move validation
├── AI/              AI stack and evaluation tests
├── Core/            Reducer and persistence tests
├── Middlewares/     Redux middleware behavior tests
└── Mocks/           Shared test fakes
```

## Async and MainActor Notes

Some Redux flows use `Task`, so tests use:
- `MainActor` assertions where required,
- `Task` suspension where needed,
- explicit synchronous dispatch context for deterministic middleware tests.

The project includes test helpers for deterministic action capture and timing-sensitive cases.

## Running tests

From Xcode:
- Use the `SixFourChessTests` scheme
- Press **Cmd+U**

From the repository root, select an installed iOS 26 or newer simulator.

```bash
xcodebuild -project SixFourChess/SixFourChess.xcodeproj \
  -scheme SixFourChessTests \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=latest' \
  test
```

For UI tests, use the `SixFourChessUITests` scheme on a dedicated simulator. The `--uitesting` launch argument supplies an in-memory game store, preferences and screenshot fixtures. Launch measurements use `--isolated-storage` to exercise normal startup with empty, disposable storage.

## Notes

- Keep tests independent from network and UI flow assumptions.
- Keep deterministic fixtures close to the tested area.
- Prefer async-safe assertions when middleware emits actions through callbacks.

