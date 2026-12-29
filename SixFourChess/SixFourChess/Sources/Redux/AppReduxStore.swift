//
//  AppReduxStore.swift
//  SixFourChess
//
//  Global Redux Store with Mutation Flow Architecture
//

import Combine
import Foundation
import SwiftUI

/// Global application store with MVI/Elm architecture
@MainActor
final class AppReduxStore: ReduxStore<AppState> {
    /// Shared store instance
    static let shared = AppReduxStore()

    private init() {
        // Create dispatch context with weak reference to store (set after init)
        let dispatchContext = DispatchContext(dispatcher: nil)

        // Configure Analytics Service with dependency injection
        AnalyticsService.shared.configure(consentManager: ConsentModule.manager)

        // Create Redux middleware chain
        let middlewares: [ReduxMiddleware] = [
            AnalyticsReduxMiddleware(), // Tracking first
            AccessibilityReduxMiddleware(), // VoiceOver announcements (passive)
            AudioHapticReduxMiddleware(), // Audio and haptic feedback (passive)
            SettingsReduxMiddleware(),
            ReplayAnalysisMiddleware(),
            AIReduxMiddleware(dispatchContext: dispatchContext),
            GameLogicReduxMiddleware(dispatchContext: dispatchContext),
            EffectsReduxMiddleware(dispatchContext: dispatchContext),
        ]

        // Initialize with ReduxStore
        super.init(
            initialState: .initial,
            reducer: appMutationReducer(),
            actionReducer: appActionReducer(),
            middlewares: middlewares
        )

        // Set weak reference to self in dispatch context (breaks circular dependency)
        dispatchContext.dispatcher = self

        if AppStorageConfiguration.current.isUITesting {
            applyUITestingLaunchConfiguration()
        } else {
            do {
                if let snapshot = try GamePersistenceController.shared.loadOrCreateSnapshot(for: state.gameState) {
                    dispatch(AppAction.game(.restoreSnapshot(snapshot: snapshot)))
                }
            } catch {
                Logger.warning("Could not resume game, preserving saved data: \(error)", subsystem: .persistence)
            }
        }
        Logger.success("Redux Store initialized", subsystem: .redux)
    }

    /// Override makeAppState since State is already AppState
    override func makeAppState(from state: AppState) -> AppState {
        return state
    }

    private func applyUITestingLaunchConfiguration() {
        let persistence = GamePersistenceController.shared

        let scenario = ScreenshotScenario.current

        do {
            let snapshot = try scenario.currentGameSnapshot()
            dispatch(AppAction.game(.restoreSnapshot(snapshot: snapshot)))
            for game in try scenario.playedGames() {
                try persistence.insertPlayedGame(game)
            }
        } catch {
            preconditionFailure("Cannot prepare screenshot scenario \(scenario.rawValue): \(error)")
        }

        // Use the restored position so the suggested move and its explanation agree.
        let board = state.gameState.board
        if scenario == .hint,
            let hintMove = board.getAllLegalMoves(for: board.currentPlayer).first(where: {
                $0.isCastling && $0.to == Position(row: 7, col: 6)
            })
        {
            let hintText = [
                "help.suggestedMove".localized + "move.shortCastle".localized,
                "",
                "help.whyGood".localized,
                "help.castles".localized,
                "help.activatesRook".localized,
            ].joined(separator: "\n")
            if ProcessInfo.processInfo.arguments.contains("--preselect-hint") {
                dispatch(AppAction.game(.selectSquare(position: hintMove.from)))
            }
            dispatch(AppAction.game(.setHint(move: hintMove)))
            dispatch(AppAction.ui(.setHintAlert(hint: hintText)))
        }
    }
}

@MainActor
enum ScreenshotScenario: String {
    case board
    case hint
    case settings
    case history
    case replay
    case tactics

    static var current: ScreenshotScenario {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--screenshot-scenario") else { return .board }
        guard args.indices.contains(index + 1),
            let scenario = ScreenshotScenario(rawValue: args[index + 1])
        else {
            preconditionFailure("Missing or unknown --screenshot-scenario value")
        }
        return scenario
    }

    func currentGameSnapshot() throws -> GameStateSnapshot {
        var moves = ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4", "Nf6"]
        if self != .hint {
            moves += ["O-O", "Be7"]
        }
        return snapshot(from: try ChessBoard.fromMoveHistory(moves), difficulty: .expert)
    }

    func playedGames() throws -> [PlayedGameRecord] {
        switch self {
        case .tactics:
            let date = Date(timeIntervalSinceReferenceDate: 700_000_000)
            // Deliberately preserve a pre-2.5 Master archive for historical replay coverage.
            return [
                PlayedGameRecord(
                    id: "tactical-demo", startedAt: date.addingTimeInterval(-60), finishedAt: date,
                    result: nil, moveHistory: ["f3", "e5", "g4", "Nc6"], moveHistoryDetailed: [],
                    mode: .ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: .master)),
                    difficulty: .master
                )
            ]
        case .history, .replay:
            // Both launches must show the same games, including the displayed finish time.
            return try [
                Self.finishedGame(
                    moves: [
                        "e4", "e5", "Nf3", "Nc6", "Bc4", "d6", "Nc3", "Bg4",
                        "Nxe5", "Bxd1", "Bxf7+", "Ke7", "Nd5#",
                    ],
                    difficulty: .medium,
                    finishedAt: Date("2026-04-30T12:15:00Z", strategy: .iso8601)
                ),
                Self.finishedGame(
                    moves: [
                        "e4", "e5", "Nf3", "Nc6", "Bc4", "Nd4", "Nxe5", "Qg5",
                        "Nxf7", "Qxg2", "Rf1", "Qxe4+", "Be2", "Nf3#",
                    ],
                    difficulty: .hard,
                    finishedAt: Date("2026-04-29T16:42:00Z", strategy: .iso8601)
                ),
                Self.finishedGame(
                    moves: [
                        "d4", "Nf6", "c4", "e6", "Nc3", "Bb4", "Nf3", "O-O",
                        "Bg5", "h6", "Bh4", "d5", "e3", "c5", "Bd3", "Nc6",
                        "O-O", "Bxc3", "bxc3", "dxc4", "Bxc4",
                        "Na5", "Bd3", "Nc6", "Bc4", "Na5", "Bd3", "Nc6", "Bc4",
                    ],
                    difficulty: .expert,
                    finishedAt: Date("2026-04-27T09:30:00Z", strategy: .iso8601)
                ),
            ]
        case .board, .hint, .settings:
            return []
        }
    }

    private func snapshot(from board: ChessBoard, difficulty: AIDifficulty) -> GameStateSnapshot {
        GameStateSnapshot(
            board: board.snapshot,
            mode: .ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: difficulty)),
            isActive: true,
            gameResult: nil,
            suggestedMove: nil,
            startedAt: Date().addingTimeInterval(-900),
            isArchivedInHistory: false,
            hintsRemaining: 3,
            savedAt: Date(),
            gameMode: nil,
            difficulty: nil,
            whiteAIEnabled: nil,
            blackAIEnabled: nil
        )
    }

    static func finishedGame(moves: [String], difficulty: AIDifficulty, finishedAt: Date) throws -> PlayedGameRecord {
        let board = try ChessBoard.fromMoveHistory(moves)
        guard let result = board.checkGameEnd() else {
            throw ChessError.corruptedMatch("Unfinished screenshot game at \(difficulty.rawValue) difficulty")
        }
        return PlayedGameRecord(
            id: "screenshot-\(difficulty.rawValue)",
            startedAt: finishedAt.addingTimeInterval(-900),
            finishedAt: finishedAt,
            result: result,
            moveHistory: board.moveHistory,
            moveHistoryDetailed: board.moveHistoryDetailed,
            mode: .ai(AIConfig(whiteEnabled: false, blackEnabled: true, difficulty: difficulty)),
            difficulty: difficulty
        )
    }
}

// MARK: - SwiftUI Environment Key

private struct AppReduxStoreKey: EnvironmentKey {
    static let defaultValue = AppReduxStore.shared
}

extension EnvironmentValues {
    var appReduxStore: AppReduxStore {
        get { self[AppReduxStoreKey.self] }
        set { self[AppReduxStoreKey.self] = newValue }
    }
}

// MARK: - View Extension

extension View {
    /// Inject the mutation store into the environment
    func withAppReduxStore() -> some View {
        self.environment(\.appReduxStore, AppReduxStore.shared)
    }
}
