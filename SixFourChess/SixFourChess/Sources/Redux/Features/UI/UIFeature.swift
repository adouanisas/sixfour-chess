//
//  UIFeature.swift
//  SixFourChess
//

import Foundation

enum GameAlert: Equatable, Identifiable {
    case gameResult
    case promotion
    case aiPromotion
    case error
    case newGameConfirmation

    var id: String {
        switch self {
        case .gameResult: return "gameResult"
        case .promotion: return "promotion"
        case .aiPromotion: return "aiPromotion"
        case .error: return "error"
        case .newGameConfirmation: return "newGameConfirmation"
        }
    }
}

enum ActiveSheet: Equatable, Identifiable {
    case hint
    case history

    var id: String {
        switch self {
        case .hint: return "hint"
        case .history: return "history"
        }
    }
}

struct CloudAIFailure: Equatable {
    enum Operation { case aiMove, hint }

    let operation: Operation
    let isNetwork: Bool

    /// Apply the difficulty change before starting the search on the same board.
    func recoveryActions(offline: Bool) -> [AppAction] {
        var actions: [AppAction] = [.ui(.setCloudError(nil))]
        if offline {
            actions.append(.game(.continueOffline))
        }
        actions.append(.game(operation == .hint ? .requestHint : .triggerAIMove))
        return actions
    }
}

struct UIState: Equatable {
    enum CurrentScreen {
        case game
    }

    var replayAnalysis: ReplayAnalysis?
    var currentScreen: CurrentScreen
    var activeAlert: GameAlert?
    var activeSheet: ActiveSheet?
    var showSettings: Bool
    var promotionMoves: [Move]
    var aiPromotionPieceType: PieceType?
    var aiPromotionMove: Move?
    var currentHint: String
    var errorAlertTitle: String
    var errorAlertMessage: String
    var cloudError: CloudAIFailure?
    var currentMoveComment: MoveComment?
    var animatingMove: Move?

    static let initial = UIState(
        currentScreen: .game,
        activeAlert: nil,
        activeSheet: nil,
        showSettings: false,
        promotionMoves: [],
        aiPromotionPieceType: nil,
        aiPromotionMove: nil,
        currentHint: "",
        errorAlertTitle: "",
        errorAlertMessage: "",
        cloudError: nil,
        currentMoveComment: nil,
        animatingMove: nil
    )

    var showPromotionAlert: Bool { activeAlert == .promotion }
    var showAIPromotionAlert: Bool { activeAlert == .aiPromotion }
    var showAITurnAlert: Bool { false }
    var showHintAlert: Bool { activeSheet == .hint }
    var showErrorAlert: Bool { activeAlert == .error }
}

enum UIAction: ReduxAction {
    case analyzeReplay(UUID, ReplayTimeline)
    case dismissAnalysis(UUID)
    case showGame
    case setSettingsVisible(Bool)
    case setPromotionAlert(moves: [Move])
    case setAIPromotionAlert(pieceType: PieceType?, move: Move?)
    case setAITurnAlertVisible(Bool)
    case setHintAlert(hint: String)
    case setErrorAlert(title: String, message: String)
    case animateMove(move: Move)
    case completeAnimatedMove
    case showAlert(GameAlert)
    case dismissAlert
    case showSheet(ActiveSheet)
    case dismissSheet
    case setCloudError(CloudAIFailure?)
    case showMoveComment(MoveComment)
    case clearMoveComment
}

extension AppState {
    var newGameAction: AppAction? {
        guard !gameState.isThinking, uiState.animatingMove == nil else { return nil }
        if gameState.gameResult != nil || gameState.board.moveHistory.isEmpty {
            return .game(.resetGame)
        }
        return .ui(.showAlert(.newGameConfirmation))
    }

    func animationCompletionActions(for move: Move) -> [AppAction] {
        // A reset or a replacement animation may have overtaken the callback.
        guard uiState.animatingMove == move else { return [] }
        return [.game(.makeMove(move: move)), .ui(.completeAnimatedMove)]
    }
}

let uiReducer: ReduxReducer<UIState> = { state, action in
    if let gameAction = (action as? AppAction)?.gameAction {
        switch gameAction {
        case .newGame, .resetGame, .restoreSnapshot, .endGame:
            state.animatingMove = nil
            state.cloudError = nil
        case .makeMove, .changeDifficulty, .continueOffline:
            state.cloudError = nil
        default:
            break
        }
        return
    }
    guard let uiAction = (action as? AppAction)?.uiAction else { return }

    switch uiAction {
    case .analyzeReplay(let id, _):
        state.replayAnalysis = ReplayAnalysis(id: id)
    case .dismissAnalysis(let id):
        if state.replayAnalysis?.id == id { state.replayAnalysis = nil }
    case .showGame:
        state.currentScreen = .game

    case .setSettingsVisible(let visible):
        state.showSettings = visible

    case .setPromotionAlert(let moves):
        state.promotionMoves = moves
        if !moves.isEmpty {
            state.activeAlert = .promotion
        } else if state.activeAlert == .promotion {
            state.activeAlert = nil
        }

    case .setAIPromotionAlert(let pieceType, let move):
        state.aiPromotionPieceType = pieceType
        state.aiPromotionMove = move
        if pieceType != nil {
            state.activeAlert = .aiPromotion
        } else if state.activeAlert == .aiPromotion {
            state.activeAlert = nil
        }

    case .setAITurnAlertVisible:
        break

    case .setHintAlert(let hint):
        state.currentHint = hint
        if !hint.isEmpty {
            state.activeSheet = .hint
        } else if state.activeSheet == .hint {
            state.activeSheet = nil
        }

    case .setErrorAlert(let title, let message):
        state.errorAlertTitle = title
        state.errorAlertMessage = message
        if !title.isEmpty {
            state.activeAlert = .error
        } else if state.activeAlert == .error {
            state.activeAlert = nil
        }

    case .animateMove(let move):
        state.animatingMove = move

    case .completeAnimatedMove:
        state.animatingMove = nil

    case .showAlert(let alert):
        state.activeAlert = alert

    case .dismissAlert:
        state.activeAlert = nil

    case .showSheet(let sheet):
        state.activeSheet = sheet

    case .dismissSheet:
        state.activeSheet = nil

    case .setCloudError(let failure):
        state.cloudError = failure

    case .showMoveComment(let comment):
        state.currentMoveComment = comment

    case .clearMoveComment:
        state.currentMoveComment = nil
    }
}

extension AppAction {
    var uiAction: UIAction? {
        if case .ui(let action) = self {
            return action
        }
        return nil
    }
}
