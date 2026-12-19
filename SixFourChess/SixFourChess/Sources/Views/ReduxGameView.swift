//
//  ReduxGameView.swift
//  SixFourChess
//

import SwiftUI
import UIKit

private struct AppReduxStoreFocusedValueKey: FocusedValueKey {
    typealias Value = AppReduxStore
}

extension FocusedValues {
    var appReduxStore: AppReduxStore? {
        get { self[AppReduxStoreFocusedValueKey.self] }
        set { self[AppReduxStoreFocusedValueKey.self] = newValue }
    }
}

struct ReduxGameView: View {
    @Environment(\.appReduxStore) private var appStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var activeAlertBinding: Binding<GameAlert?> {
        Binding(
            get: {
                let alert = appStore.state.uiState.activeAlert
                return alert == .promotion ? nil : alert
            },
            set: { if $0 == nil { appStore.dispatch(AppAction.ui(.dismissAlert)) } }
        )
    }

    private var activeSheetBinding: Binding<ActiveSheet?> {
        Binding(
            get: { appStore.state.uiState.activeSheet },
            set: { if $0 == nil { appStore.dispatch(AppAction.ui(.dismissSheet)) } }
        )
    }

    var body: some View {
        let gameState = appStore.state.gameState
        let uiState = appStore.state.uiState

        let content = NavigationStack {
            ZStack {
                GameBackgroundView()

                gameContentView(gameState: gameState, uiState: uiState)
                    .toolbar {
                        ToolbarItem(placement: .principal) {
                            VStack(spacing: 1) {
                                Text("home.title".localized)
                                    .font(.system(size: 20, weight: .bold, design: .serif))

                                Text("home.subtitle".localized)
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .textCase(.uppercase)
                                    .tracking(1.3)
                            }
                            .multilineTextAlignment(.center)
                        }

                        if #available(iOS 27, *) {
                            ToolbarItem(placement: .topBarPinnedTrailing) {
                                settingsNavigationLink
                            }
                        } else {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                settingsNavigationLink
                            }
                        }
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarBackground(.clear, for: .navigationBar)
        }
        .sheet(item: activeSheetBinding) { sheet in
            switch sheet {
            case .hint:
                HintSheetView(
                    hintText: uiState.currentHint,
                    suggestedMove: gameState.suggestedMove,
                    hintsRemaining: gameState.hintsRemaining,
                    onPlayMove: playSuggestedMove
                )
            case .history:
                CurrentGameHistoryView(moveHistory: gameState.board.moveHistory)
            }
        }

        presentingGameAlert(on: content, gameState: gameState, uiState: uiState)
            .focusedSceneValue(\.appReduxStore, appStore)
            .onChange(of: gameState.gameResult) { _, newValue in
                guard newValue != nil else { return }
                appStore.dispatch(AppAction.ui(.showAlert(.gameResult)))
            }
    }

    private var settingsNavigationLink: some View {
        NavigationLink {
            ReduxSettingsView()
        } label: {
            Image(systemName: "gear")
        }
        .accessibilityIdentifier("settingsButton")
        .accessibilityLabel("a11y.toolbar.settings".localized)
    }

    @ViewBuilder
    private func presentingGameAlert<Content: View>(
        on content: Content,
        gameState: GameState,
        uiState: UIState
    ) -> some View {
        let title = activeAlertBinding.wrappedValue.map(alertTitle(for:)) ?? ""

        if #available(iOS 27, *) {
            content.alert(title, item: activeAlertBinding) { alert in
                alertActions(for: alert, gameState: gameState, uiState: uiState)
            } message: { alert in
                alertMessage(for: alert, gameState: gameState, uiState: uiState)
            }
        } else {
            content.alert(
                title,
                isPresented: Binding(
                    get: { activeAlertBinding.wrappedValue != nil },
                    set: { if !$0 { activeAlertBinding.wrappedValue = nil } }
                ),
                presenting: activeAlertBinding.wrappedValue
            ) { alert in
                alertActions(for: alert, gameState: gameState, uiState: uiState)
            } message: { alert in
                alertMessage(for: alert, gameState: gameState, uiState: uiState)
            }
        }
    }

    private func alertTitle(for alert: GameAlert) -> String {
        switch alert {
        case .gameResult:
            return "game.result.title".localized
        case .promotion:
            return ""
        case .aiPromotion:
            return "promotion.aiTitle".localized
        case .error:
            return appStore.state.uiState.errorAlertTitle
        case .newGameConfirmation:
            return "alert.newGame.title".localized
        }
    }

    @ViewBuilder
    private func alertActions(for alert: GameAlert, gameState: GameState, uiState: UIState) -> some View {
        switch alert {
        case .gameResult:
            Button("action.newGame".localized) {
                appStore.dispatch(AppAction.game(.resetGame))
            }
            Button("action.ok".localized, role: .cancel) {}

        case .promotion:
            EmptyView()

        case .aiPromotion:
            Button("action.ok".localized) {
                if let move = uiState.aiPromotionMove {
                    appStore.dispatch(AppAction.ui(.setAIPromotionAlert(pieceType: nil, move: nil)))
                    appStore.dispatch(AppAction.ui(.animateMove(move: move)))
                }
            }

        case .error:
            Button("action.ok".localized, role: .cancel) {
                appStore.dispatch(AppAction.ui(.setErrorAlert(title: "", message: "")))
            }

        case .newGameConfirmation:
            Button("action.cancel".localized, role: .cancel) {}
            Button("action.newGame".localized, role: .destructive) {
                appStore.dispatch(AppAction.game(.resetGame))
            }

        }
    }

    @ViewBuilder
    private func alertMessage(for alert: GameAlert, gameState: GameState, uiState: UIState) -> some View {
        switch alert {
        case .gameResult:
            Text(gameState.gameResult?.description ?? "")
        case .promotion:
            EmptyView()
        case .aiPromotion:
            if let pieceType = uiState.aiPromotionPieceType {
                Text("promotion.aiMessage".localized(with: pieceType.localizedName))
            }
        case .error:
            Text(uiState.errorAlertMessage)
        case .newGameConfirmation:
            Text("alert.newGame.message".localized)
        }
    }

    @ViewBuilder
    private func gameContentView(gameState: GameState, uiState: UIState) -> some View {
        let flipBoard = shouldFlipBoard(gameState: gameState)
        let topColor: PieceColor = flipBoard ? .white : .black
        let bottomColor: PieceColor = flipBoard ? .black : .white

        GeometryReader { geometry in
            // Navigation transitions can briefly propose a zero-width container.
            let contentWidth = max(0, min(geometry.size.width - 28, 760))
            let boardWidth = max(
                0, min(contentWidth, UIDevice.current.userInterfaceIdiom == .pad ? 620 : geometry.size.width - 32))
            let hasPrompt = uiState.cloudError != nil || uiState.activeAlert == .promotion
            let expandForPrompt = hasPrompt && (typeSize >= .xxLarge || geometry.size.height < boardWidth + 320)

            let content = VStack(spacing: 0) {
                Spacer(minLength: 8)

                VStack(spacing: 14) {
                    playerInfoSection(color: topColor, gameState: gameState)
                        .frame(maxWidth: contentWidth)
                        .accessibilitySortPriority(2)

                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(AppTheme.cardBackgroundColor(for: colorScheme).opacity(colorScheme == .dark ? 0.20 : 0.24))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.black.opacity(colorScheme == .dark ? 0.18 : 0.08), lineWidth: 1)
                            }
                            .shadow(color: .black.opacity(colorScheme == .dark ? 0.24 : 0.08), radius: 10, y: 5)

                        VStack(spacing: 0) {
                            ZStack {
                                ChessBoardView(
                                    board: gameState.board,
                                    selectedPosition: gameState.selectedPosition,
                                    availableMoves: gameState.availableMoves,
                                    onSquareTapped: { position in
                                        await handleSquareTapped(position)
                                    },
                                    isFlipped: flipBoard,
                                    animatingMove: uiState.animatingMove,
                                    onAnimationCompleted: { move in
                                        appStore.dispatch(appStore.state.animationCompletionActions(for: move))
                                    },
                                    accessibilityMode: gameState.gameResult == nil && !hasPrompt ? .interactive : .disabled
                                )
                                .allowsHitTesting(!hasPrompt)
                                .accessibilityHidden(hasPrompt)

                                if let failure = uiState.cloudError {
                                    cloudErrorOverlay(failure)
                                }

                                if uiState.activeAlert == .promotion {
                                    promotionPickerOverlay(color: gameState.board.currentPlayer)
                                }
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Color.black.opacity(0.08), lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .padding(5)
                    }
                    .frame(width: boardWidth, height: expandForPrompt ? nil : boardWidth)
                    .id("gameBoard")
                    .allowsHitTesting(gameState.gameResult == nil)
                    .opacity(gameState.gameResult == nil ? 1 : 0.92)
                    .accessibilitySortPriority(1)

                    playerInfoSection(color: bottomColor, gameState: gameState)
                        .frame(maxWidth: contentWidth)
                        .accessibilitySortPriority(0)
                }
                .frame(maxWidth: .infinity)

                Spacer(minLength: 10)

                GameControlBar()
                    .frame(maxWidth: contentWidth)
                    .accessibilitySortPriority(-1)
                    .padding(.bottom, 8)
            }
            // Changing Dynamic Type during a clipping audit must not replace the scroll view.
            ScrollViewReader { reader in
                ScrollView {
                    content.frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: hasPrompt, initial: true) { _, visible in
                    if visible { reader.scrollTo("gameBoard", anchor: .top) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
        .overlay(alignment: .bottom) {
            if let comment = uiState.currentMoveComment {
                MoveCommentToastView(comment: comment)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring(duration: 0.35), value: comment)
            }
        }
        .onAppear {
            if UIAccessibility.isVoiceOverRunning {
                AccessibilityService.shared.cancelAll()
                AccessibilityService.shared.announceGameSummary(gameState: gameState)
            }
        }
    }

    @ViewBuilder
    private func playerInfoSection(color: PieceColor, gameState: GameState) -> some View {
        PlayerInfoView(
            color: color,
            capturedPieces: GameSelectors.capturedPieces(for: color, state: gameState),
            isCurrentPlayer: GameSelectors.isCurrentPlayer(color, state: gameState),
            isThinking: gameState.isThinking && gameState.board.currentPlayer == color,
            isBot: GameSelectors.isAI(color, state: gameState),
            playerName: nil
        )
    }

    private func shouldFlipBoard(gameState: GameState) -> Bool {
        gameState.gameMode == .playerVsAI && gameState.whiteAIEnabled && !gameState.blackAIEnabled
    }

    @MainActor
    private func handleSquareTapped(_ position: Position) async {
        let gameState = appStore.state.gameState

        guard gameState.gameResult == nil else {
            AccessibilityService.shared.enqueue("a11y.announce.gameOver".localized)
            return
        }

        guard !gameState.isThinking else {
            AccessibilityService.shared.enqueue("a11y.announce.aiThinking".localized)
            return
        }

        guard !gameState.isCurrentPlayerAI else {
            AccessibilityService.shared.enqueue("a11y.announce.aiThinking".localized)
            return
        }

        guard gameState.canCurrentPlayerMove else {
            return
        }

        if let selectedPos = gameState.selectedPosition {
            if let move = GameSelectors.move(to: position, state: gameState) {
                playHumanMove(move)
            } else if position == selectedPos {
                appStore.dispatch(AppAction.game(.deselectSquare))
                AccessibilityService.shared.enqueue("a11y.announce.deselected".localized)
            } else if let piece = gameState.board.piece(at: position),
                piece.color == gameState.board.currentPlayer
            {
                appStore.dispatch(AppAction.game(.selectSquare(position: position)))
            } else {
                appStore.dispatch(AppAction.game(.deselectSquare))
            }
        } else if let piece = gameState.board.piece(at: position),
            piece.color == gameState.board.currentPlayer
        {
            appStore.dispatch(AppAction.game(.selectSquare(position: position)))
        }
    }

    private func playSuggestedMove() {
        let state = appStore.state
        let game = state.gameState
        appStore.dispatch(AppAction.ui(.setHintAlert(hint: "")))

        // Resolve the move on the current board independently of the selected square.
        guard state.uiState.showHintAlert, state.uiState.animatingMove == nil,
            state.uiState.activeAlert == nil, state.uiState.cloudError == nil,
            game.isActive, game.gameResult == nil, game.canCurrentPlayerMove, !game.isThinking,
            let hint = game.suggestedMove,
            let move = game.board.getAllLegalMoves(for: game.board.currentPlayer).first(where: {
                $0.from == hint.from && $0.to == hint.to && $0.promotionType == hint.promotionType
            })
        else { return }
        playHumanMove(move)
    }

    private func playHumanMove(_ move: Move) {
        if move.promotionType != nil {
            appStore.dispatch(AppAction.ui(.setPromotionAlert(moves: generatePromotionMoves(for: move))))
        } else {
            appStore.dispatch(AppAction.game(.deselectSquare))
            appStore.dispatch(AppAction.ui(.animateMove(move: move)))
        }
    }

    private func generatePromotionMoves(for move: Move) -> [Move] {
        [PieceType.queen, .rook, .bishop, .knight].map { type in
            Move(
                from: move.from,
                to: move.to,
                piece: move.piece,
                capturedPiece: move.capturedPiece,
                promotionType: type
            )
        }
    }

    @ViewBuilder
    private func promotionPickerOverlay(color: PieceColor) -> some View {
        let options = UISelectors.promotionOptions(state: appStore.state.uiState)
        ZStack {
            Color.black.opacity(0.35)
                .onTapGesture {}

            VStack(spacing: 12) {
                Text("promotion.title".localized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                let choices =
                    typeSize >= .xxLarge
                    ? AnyLayout(VStackLayout(spacing: 12))
                    : AnyLayout(HStackLayout(spacing: 16))
                choices {
                    ForEach(options, id: \.self) { pieceType in
                        Button {
                            appStore.dispatch(AppAction.game(.promotePawn(to: pieceType)))
                        } label: {
                            VStack(spacing: 6) {
                                PieceIconBuilder.piece(type: pieceType, color: color, size: 44)
                                Text(pieceType.localizedName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 4)
                            .frame(width: typeSize >= .xxLarge ? nil : 64)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(20)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.2), radius: 12)
        }
    }

    @ViewBuilder
    private func cloudErrorOverlay(_ failure: CloudAIFailure) -> some View {
        VStack(spacing: 12) {
            Label("cloud.error.title".localized, systemImage: failure.isNetwork ? "wifi.slash" : "exclamationmark.icloud")
                .font(.headline)

            Text(failure.isNetwork ? "cloud.error.network".localized : "cloud.error.api".localized)
                .font(.subheadline)

            Button {
                appStore.dispatch(failure.recoveryActions(offline: false))
            } label: {
                Label("cloud.error.retry".localized, systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)

            Button("cloud.error.local".localized) {
                appStore.dispatch(failure.recoveryActions(offline: true))
            }
            .buttonStyle(.bordered)

            if failure.operation == .hint {
                Button("action.cancel".localized, role: .cancel) {
                    appStore.dispatch(AppAction.ui(.setCloudError(nil)))
                }
            }
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: 300)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.3), radius: 12)
    }

    private var adaptiveSpacing: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? 12 : 8
    }
}
