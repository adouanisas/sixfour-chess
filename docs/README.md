# SixFour developer documentation

See the [submission checklist](./APP_STORE_SUBMISSION_V2.md) and [screenshot guide](../documentation/product/SCREENSHOTS.md). The [privacy pages](../privacy/) are versioned. SixFour 2.2.2 uses [v2.2](../privacy/v2.2/). SixFour 2.3.0 uses [v2.3](../privacy/v2.3/) for guided replay.

## 🧱 Project architecture

The app is organized around a few clear layers:

- `Sources/Views`: SwiftUI screens and reusable UI components.
- `Sources/Redux`: application state, actions, reducers, and middleware.
- `Sources/Engine`: chess rules, move generation, and board state.
- `Sources/AI`: local and remote chess evaluation logic.
- `Sources/Storage`: persistence for game history, snapshots, and user settings.
- `Sources/ConsentModule`: privacy and consent flows.

This structure keeps UI, game logic, AI, and persistence separated so the codebase stays maintainable and easier to review.
