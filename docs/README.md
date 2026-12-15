# SixFour developer documentation

See the [submission checklist](./APP_STORE_SUBMISSION_V2.md) and [screenshot guide](../documentation/product/SCREENSHOTS.md).

## Privacy policies

SixFour 2.2.x uses [v2.2](../privacy/v2.2/). SixFour 2.3.x and 2.4.x share [v2.3](../privacy/v2.3/). Before each release, check that the policy still describes how the app handles data. Reuse the same URLs while the policy applies. Keep the revision date in all three languages and preserve earlier policy URLs when a new policy is needed.

## 🧱 Project architecture

The app is organized around a few clear layers:

- `Sources/Views`: SwiftUI screens and reusable UI components.
- `Sources/Redux`: application state, actions, reducers, and middleware.
- `Sources/Engine`: chess rules, move generation, and board state.
- `Sources/AI`: local and remote chess evaluation logic.
- `Sources/Storage`: persistence for game history, snapshots, and user settings.
- `Sources/ConsentModule`: privacy and consent flows.

This structure keeps UI, game logic, AI, and persistence separated so the codebase stays maintainable and easier to review.
