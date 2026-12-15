# SixFourChess Architecture (Current Release)

Last updated: 2026-12-15

## Overview

SixFourChess is a local-first SwiftUI chess app on iOS with a Redux-style state machine.

Current shipped behavior:
- Single gameplay loop: player vs AI.
- AI opponent can be configured by difficulty and color.
- Optional Master analysis through Lichess Cloud Eval, with Stockfish Online as a fallback.
- Move history, replay, and board persistence are local-first (SwiftData + `UserDefaults`).
- In debug builds, local usage logs require consent.

## Core Architecture

The app follows a unidirectional data flow:

`View -> Action -> Reducer -> Middleware -> State -> View`

- `View`: SwiftUI screens in `Sources/Views`.
- `Action`: `AppAction` with two namespaces (`game`, `ui`) and `AppReducer` composition in `Sources/Redux`.
- `Reducer`: pure game state updates (`GameState` / `UIState`) in `Sources/Redux/Features`.
- `Middleware`: async effects and side effects, then optional `Mutation` updates.
- `State`: root `AppState` with:
  - `gameState: GameState`
  - `uiState: UIState`

## Folder Structure

```
SixFourChess/SixFourChess/Sources/
  AI/                AI stack: Stockfish, RAG, NNUE, opening book, cloud fallback
  ConsentModule/     CMP and privacy preferences
  Engine/            Core chess engine and move validation
  Models/            Domain types (moves, pieces, results, board positions)
  Redux/
    Core/           Store, middleware protocol, reducers
    Features/       Game and UI state/reducers
    Middlewares/    AI orchestration, persistence, analytics, accessibility, audio/haptics
    Selectors/      Derived read models
  Services/         Analytics, accessibility, audio, haptics
  Storage/          SwiftData models and persistence controllers
  Theme/            Design tokens and reusable UI styles
  Views/            SwiftUI screens and reusable components
```

## State Pipeline

`AppReduxStore.swift` wires:
- initial state: `AppState.initial`
- reducer: `appMutationReducer()`
- action reducer: `appActionReducer()`
- middleware chain (in execution order):
  1. `AnalyticsReduxMiddleware`
  2. `AccessibilityReduxMiddleware`
  3. `AudioHapticReduxMiddleware`
  4. `SettingsReduxMiddleware`
  5. `ReplayAnalysisMiddleware`
  6. `AIReduxMiddleware`
  7. `GameLogicReduxMiddleware`
  8. `EffectsReduxMiddleware`

Middleware executes side effects (move generation, async AI, persistence, analytics logging, vibration/audio announcements), then updates state where needed through mutations.

## Gameplay Flow (Current)

- `selectSquare(position:)`
  - Middleware computes legal moves and updates `availableMoves`.
- `makeMove(move:)`
  - Reducer applies the move.
  - Middleware computes commentary and optional move hint side effects.
  - `EffectsReduxMiddleware` persists state and archives finished games.
- Game end detection is performed in game reducer after each legal move.
- If next turn is AI, `EffectsReduxMiddleware` dispatches `.triggerAIMove`.
- AI middleware calculates a move and dispatches `.aiMoveCalculated(move:)`.

## Tactical replay in 2.4

The replay screen builds a validated timeline before offering analysis. A UI action starts a cancellable service in ReplayAnalysisMiddleware. It sends a value copy of the timeline to ReplayTactics off the main actor. Closing the game cancels the request and clears its transient state. A request identifier keeps stale results out of a newer session.

Replay frames omit undo history. ReplayTactics rebuilds one history from the validated moves to preserve repetition and fifty-move draws. It stops at a terminal position and never scans past the validated prefix. A legal mating move found after one decision is also the evidence for a missed mate if the next move fails to mate. A conceded mate requires a defense against every legal mating reply.

For exposure, compare legal captures before and after the move. Check immediate legal recaptures on the resulting board, including captures after promotion and en passant. Show only a factual observation when no example eliminates the threat without allowing an immediate mate or an unreciprocated capture. A sacrifice can have compensation.

One chronological row per half-move combines the original event and tactical categories. The summary counts each decision once per side and category, even if several pieces are exposed. A comparison derives a separate board from the preceding frame. Results stay in memory and never enter game actions, hints, cloud evaluation, analytics or persistence.

## AI Stack

- `AIReduxMiddleware` owns AI providers by color:
  - Legacy `ChessAI` (Negamax + evaluation) as fallback.
  - RAG stack when available (`RAGChessAI`, board encoder, opening book, optional NNUE).
  - Cloud AI (`StockfishCloudAI`) for `.master` when remote analysis is needed.
- Provider selection logic is dynamic and degrades safely if optional assets are missing.

## Persistence

- `GamePersistenceController` persists board state and active game snapshots using SwiftData.
- Finished games are archived for replay.
- `EffectsReduxMiddleware` triggers persistence after meaningful game mutations (move, new game, mode changes, end game).

## Accessibility and Observability

- `AccessibilityReduxMiddleware` and `AudioHapticReduxMiddleware` provide:
  - VoiceOver announcements
  - Haptic and sound feedback
- `ConsentModule` controls optional usage logs. The selected difficulty controls remote analysis.

## Security and Privacy Boundaries

What is still remote:
- Master can send a FEN position to Lichess Cloud Eval and then Stockfish Online for moves and hints.

What is local:
- Chess engine and game state transitions.
- Match history and replay data.
- UI state and user settings.
- Optional usage logs in debug builds. The app has no analytics or crash upload service.

## Notes for Open Source Review

This architecture is intentionally kept compact and practical:
- single gameplay entry path (no shipped online multiplayer service layer),
- explicit action boundaries in Redux,
- deterministic local state transition logic,
- modular AI infrastructure with safe fallback behavior.
