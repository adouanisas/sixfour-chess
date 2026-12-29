# SixFour developer documentation

See the [submission checklist](./APP_STORE_SUBMISSION_V2.md) and [screenshot guide](../documentation/product/SCREENSHOTS.md).

## Privacy policies

The [support site](https://github.com/adouanisas/six-four-chess-site) maintains the policy pages. The app links to the last applicable policy in each language. SixFour 2.2.x uses [v2.2](https://adouanisas.github.io/six-four-chess-site/privacy/v2.2/). SixFour 2.3.x and 2.4.x share [v2.3](https://adouanisas.github.io/six-four-chess-site/privacy/v2.3/). SixFour 2.5.x uses [v2.5](https://adouanisas.github.io/six-four-chess-site/privacy/v2.5/). Keep every earlier URL available after publishing a newer policy.

## 🧱 Project architecture

The app is organized around a few clear layers:

- `Sources/Views`: SwiftUI screens and reusable UI components.
- `Sources/Redux`: application state, actions, reducers, and middleware.
- `Sources/Engine`: chess rules, move generation, and board state.
- `Sources/AI`: on-device chess evaluation logic.
- `Sources/Storage`: persistence for game history, snapshots, and user settings.
- `Sources/ConsentModule`: privacy and consent flows.

This structure keeps UI, game logic, AI, and persistence separated so the codebase stays maintainable and easier to review.
