# App Behavior and Key Flows

This document reflects runtime behavior of the current branch.

## 1. App entry and consent

- App launches with splash.
- If CMP choice is missing, consent banner is shown.
- Consent enables optional local usage logs in debug builds.
- Choosing Master separately enables remote position analysis for AI moves and hints.

## 2. Gameplay loop

The app runs a local AI loop:
- board setup
- legal move selection
- move execution
- game status checks (checkmate/stalemate/threefold/50-move)
- optional AI continuation

`AppReduxStore` is the single source of runtime truth.

## 3. Data and persistence

- `GamePersistenceController` restores snapshots on startup. A modern snapshot carries its game mode. Legacy AI flags determine the side to play when the mode is missing. Inconsistent legacy flags and out-of-bounds squares fail decoding so the original data can be preserved.
- Every meaningful game action is persisted through `EffectsReduxMiddleware`.
- Finished games are archived for replay.
- Unit tests, UI scenarios and launch measurements use disposable game and preference stores.
- No online lobby, no match invitations, no match join/reconnect logic in active flow.

## 4. AI behavior

- AI is configured through `GameModeState.aiConfig`.
- `AIReduxMiddleware` orchestrates:
  - local fallback (`ChessAI`)
  - optional RAG pipeline (board encoder, opening book, optional NNUE/vector)
  - optional remote provider (`StockfishCloudAI`) in high-difficulty flow
- Fallback chain is safe: local options remain usable even if optional assets are unavailable.

## 5. Feedback and accessibility

- Comments use the position after the move. Captures identify the piece taken without assuming a recapture.
- The accessibility middleware announces game events and optional positional advice. The visual toast does not repeat those announcements.
- Audio/haptic cues run through dedicated middleware.

## 6. Error and resiliency

- Invalid actions are filtered by engine legality.
- Starting an animation or choosing a promotion cancels a pending hint. A late response cannot open the hint sheet or spend a hint.
- On a Master failure, `UIState.cloudError` remembers whether the player requested a hint or the AI was moving. Retry repeats that operation. Players may dismiss a failed hint.
- Continuing offline retries the operation locally at Expert level. The saved game keeps this choice on relaunch. The next game returns to Master unless the player explicitly selects a level in Settings.

## 7. Scope and deprecations

Any online/multiplayer flows in older docs (matchmaking, Firebase sync, deep-link match joins) are historical and no longer represent this branch.

