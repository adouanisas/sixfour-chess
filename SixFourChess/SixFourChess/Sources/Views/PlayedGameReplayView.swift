import SwiftUI

struct PlayedGameReplayView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @AccessibilityFocusState(for: .voiceOver) private var explanationFocused: Bool

    @Environment(\.appReduxStore) private var store
    @State private var comparison: ReplayComparison?
    @State private var request = UUID()
    let game: PlayedGameRecord

    private var analysis: ReplayAnalysis? {
        let value = store.state.uiState.replayAnalysis
        return value?.id == request ? value : nil
    }

    private var selectedFindings: [TacticalFinding] {
        analysis?.findings?.filter { $0.ply == currentPly } ?? []
    }

    @State private var timeline: ReplayTimeline?
    @State private var loadFailed = false
    @State private var currentPly = 0
    @State private var showingMoments = false
    @State private var jumpedToMoment = false

    private var cardColor: Color {
        AppTheme.cardBackgroundColor(for: colorScheme)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 16) {
                        summaryCard

                        if let timeline {
                            let frame = timeline.frames[currentPly]
                            replayBoard(frame.state)
                            moveStatusCard(frame, count: timeline.recordedCount)
                                .id("status")
                        } else if !loadFailed {
                            ProgressView("replay.loading".localized)
                        }
                    }
                    .frame(maxWidth: 620)
                    .padding()
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: currentPly) {
                    // Scroll only as far as necessary when the explanation grows.
                    scrollToMove(reader)
                }
                .sheet(
                    isPresented: $showingMoments,
                    onDismiss: {
                        guard jumpedToMoment else { return }
                        jumpedToMoment = false
                        scrollToMove(reader)
                        // The explanation is already on screen. Focus is its only announcement.
                        if voiceOverEnabled {
                            explanationFocused = true
                        }
                    }
                ) {
                    if let timeline {
                        ReplayMomentsSheet(timeline: timeline, currentPly: currentPly, analysis: analysis) {
                            request = UUID()
                            store.dispatch(AppAction.ui(.analyzeReplay(request, timeline)))
                        } select: { ply in
                            currentPly = ply
                            jumpedToMoment = true
                            showingMoments = false
                        }
                    }
                }
            }

            if let timeline {
                replayControls(lastPly: timeline.frames.count - 1)
                    .frame(maxWidth: 620)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
            }
        }
        .sheet(item: $comparison) { pair in
            ReplayComparisonView(comparison: pair, board: replayBoard)
        }
        .background(GameBackgroundView())
        .tint(AppTheme.replayActionColor(for: colorScheme))
        .navigationTitle("history.played.detail.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            if analysis != nil { store.dispatch(AppAction.ui(.dismissAnalysis(request))) }
        }
        .task {
            guard timeline == nil, !loadFailed else { return }
            do {
                let replay = try await Self.buildTimeline(
                    notation: game.moveHistory,
                    details: game.moveHistoryDetailed,
                    result: game.result
                )
                try Task.checkCancellation()
                timeline = replay
            } catch is CancellationError {
                return
            } catch {
                loadFailed = true
            }
        }
    }

    // Keep cancellation structured and pass only immutable replay inputs off the main actor.
    @concurrent
    nonisolated private static func buildTimeline(
        notation: [String], details: [Move], result: GameResult?
    ) async throws -> ReplayTimeline {
        try ReplayTimeline.build(notation: notation, details: details, result: result)
    }

    private func scrollToMove(_ reader: ScrollViewProxy) {
        if !selectedFindings.isEmpty || (typeSize.isAccessibilitySize && timeline?.frames[currentPly].moment != nil) {
            // On a small screen the sentence can be taller than the viewport.
            reader.scrollTo("explanation", anchor: .top)
        } else {
            reader.scrollTo("status")
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(game.resultText)
                .font(.headline)
                .themedForeground(colorScheme)

            Text(
                "history.played.meta".localized(
                    with: game.difficulty.localizedName,
                    game.finishedAt.formatted(date: .abbreviated, time: .shortened)
                )
            )
            .font(.caption)
            .foregroundStyle(.primary)

            if let stoppedAt = timeline?.stoppedAt ?? (loadFailed ? 1 : nil) {
                Text(
                    stoppedAt > game.moveHistory.count && !loadFailed
                        ? "replay.missingNotation".localized
                        : "replay.stopped".localized(with: stoppedAt)
                )
                .font(.subheadline)
                .accessibilityIdentifier("replay_stopped")
            } else if timeline?.resultMismatch == true {
                Text("replay.mismatch".localized)
                    .font(.subheadline)
                    .accessibilityIdentifier("replay_mismatch")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(cardColor, in: RoundedRectangle(cornerRadius: 18))
    }

    private func replayBoard(_ state: ChessState) -> some View {
        ChessBoardView(
            board: ChessBoard(state: state),
            selectedPosition: nil,
            availableMoves: [],
            onSquareTapped: { _ in },
            isFlipped: false,
            animatingMove: nil,
            onAnimationCompleted: nil,
            accessibilityMode: .readOnly
        )
        .allowsHitTesting(false)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(5)
        .background(cardColor.opacity(0.3), in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(-1)
    }

    private func moveStatusCard(_ frame: ReplayFrame, count: Int) -> some View {
        let header =
            typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))

        return VStack(alignment: .leading, spacing: 10) {
            header {
                VStack(alignment: .leading, spacing: 4) {
                    Text("history.replay.moveIndex".localized(with: currentPly, count))
                        .font(.subheadline.monospacedDigit())
                        .themedForeground(colorScheme)

                    Text(currentPly == 0 ? "history.replay.start".localized : frame.san)
                        .font(currentPly == 0 ? .headline : .system(.title3, design: .monospaced).weight(.semibold))
                        .themedForeground(colorScheme)
                        .accessibilityIdentifier("replay_notation")
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    showingMoments = true
                } label: {
                    Label("replay.moments".localized, systemImage: "list.bullet")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(AppTheme.accentColor(for: colorScheme).opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppTheme.replayActionColor(for: colorScheme))
                .accessibilityIdentifier("replay_moments")
            }

            if frame.moment != nil || !selectedFindings.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    if let moment = frame.moment {
                        Text(moment.explanation)
                            .accessibilityIdentifier("replay_explanation")
                    }
                    if !selectedFindings.isEmpty {
                        let kinds = TacticalFinding.Kind.allCases.filter { kind in
                            selectedFindings.contains { $0.kind == kind }
                        }
                        Text(kinds.map { TacticalText().title($0) }.joined(separator: " · "))
                            .font(.headline)
                            .foregroundStyle(.tint)
                        Text(TacticalText().explanation(selectedFindings))
                    }
                }
                .font(.body)
                .themedForeground(colorScheme)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(selectedFindings.isEmpty ? "replay_explanation" : "tactics_explanation")
                .accessibilityFocused($explanationFocused)
                .id("explanation")

                if let timeline {
                    ForEach(TacticalText().examples(selectedFindings), id: \.kind) { finding in
                        if let solution = finding.solution {
                            Button {
                                comparison = ReplayComparison(finding, in: timeline)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("tactics.compare".localized)
                                    if TacticalText().examples(selectedFindings).count > 1 {
                                        Text(TacticalText().path(solution)).font(.subheadline)
                                    }
                                }
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("tactics.compare".localized + ", " + TacticalText().path(solution))
                            .accessibilityIdentifier("tactics_compare_\(finding.kind.rawValue)")
                        }
                    }
                }
            }
        }
        .padding()
        .background(cardColor, in: RoundedRectangle(cornerRadius: 18))
    }

    private func replayControls(lastPly: Int) -> some View {
        let stackPairs = typeSize.isAccessibilitySize && verticalSizeClass != .compact
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: stackPairs ? 2 : 4)
        return LazyVGrid(columns: columns, spacing: 10) {
            replayButton(icon: "backward.end.fill", label: "history.replay.first".localized, target: 0)
            replayButton(icon: "chevron.backward", label: "history.replay.previous".localized, target: max(0, currentPly - 1))
            replayButton(icon: "chevron.forward", label: "history.replay.next".localized, target: min(lastPly, currentPly + 1))
            replayButton(icon: "forward.end.fill", label: "history.replay.last".localized, target: lastPly)
        }
    }

    private func replayButton(icon: String, label: String, target: Int) -> some View {
        let disabled = currentPly == target
        return Button {
            currentPly = target
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                Text(label)
                    .font(.caption.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(ReplayControlStyle())
        .disabled(disabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier("replay_\(icon)")
    }
}

private struct ReplayControlStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        configuration.label
            .foregroundStyle(isEnabled ? AppTheme.replayActionColor(for: colorScheme) : Color.primary)
            .background(AppTheme.cardBackgroundColor(for: colorScheme), in: shape)
            .overlay {
                if !isEnabled {
                    shape.strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

private struct ReplayMomentsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    let timeline: ReplayTimeline
    let currentPly: Int
    let analysis: ReplayAnalysis?
    let analyze: () -> Void
    let select: (Int) -> Void

    private var entries: [ReplayEntry] {
        timeline.entries(with: analysis?.findings ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                if let analysis {
                    if let findings = analysis.findings {
                        if timeline.stoppedAt != nil || timeline.resultMismatch {
                            Text("tactics.partial".localized)
                        }
                        NavigationLink {
                            ReplaySummary(
                                entries: entries,
                                partial: timeline.stoppedAt != nil || timeline.resultMismatch,
                                select: select)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "list.bullet.indent")
                                    .foregroundStyle(.tint)
                                    .accessibilityHidden(true)
                                Text("tactics.summary".localized)
                                    .lineLimit(nil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .layoutPriority(1)
                            }
                            .padding(.vertical, 6)
                        }
                        .accessibilityIdentifier("tactics_summary")
                        if findings.isEmpty {
                            Text("tactics.none".localized)
                        }
                    } else {
                        ProgressView("tactics.running".localized)
                    }
                } else if timeline.frames.count > 1 {
                    Button(action: analyze) {
                        Label("tactics.analyze".localized, systemImage: "magnifyingglass")
                    }
                    .accessibilityIdentifier("tactics_analyze")
                    .accessibilityHint("tactics.intro".localized)
                }
                if entries.isEmpty && analysis == nil {
                    Text("replay.empty".localized)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("replay_empty")
                }
                ForEach(entries) { entry in
                    Button {
                        select(entry.ply)
                    } label: {
                        row(entry)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(entry.accessibilityLabel)
                    .accessibilityAddTraits(entry.ply == currentPly ? .isSelected : [])
                    .accessibilityIdentifier("replay_moment_\(entry.ply)")
                }
            }
            .navigationTitle("replay.moments".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("replay.close".localized, systemImage: "xmark") {
                        dismiss()
                    }
                    .accessibilityIdentifier("replay_close")
                }
            }
        }
        .tint(AppTheme.replayActionColor(for: colorScheme))
        .presentationDetents([.large])
    }

    private func row(_ moment: ReplayEntry) -> some View {
        let details =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))

        return HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("\("replay.move".localized(with: moment.ply)) · \(moment.sideName)")
                    .font(.subheadline)
                    .themedForeground(colorScheme)
                details {
                    Text(moment.san)
                        .font(.system(.headline, design: .monospaced))
                        .foregroundStyle(.tint)
                    Text(moment.title)
                        .font(.headline)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)

            Spacer()
            if moment.ply == currentPly {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

struct ReplayEntry: Identifiable {
    let ply: Int
    let move: Move
    let san: String
    let moment: ReplayMoment?
    let kinds: [TacticalFinding.Kind]

    var id: Int { ply }
    var sideName: String { "color.\(move.piece.color.rawValue)".localized }
    var title: String {
        ([moment?.title].compactMap { $0 } + kinds.map { TacticalText().title($0) }).joined(separator: " · ")
    }
    var accessibilityLabel: String {
        if kinds.isEmpty, let moment { return moment.accessibilityLabel }
        return "replay.entry".localized(with: "replay.move".localized(with: ply), sideName, TacticalText().path(move), title)
    }
}

extension ReplayTimeline {
    @MainActor func entries(with findings: [TacticalFinding]) -> [ReplayEntry] {
        let groups = Dictionary(grouping: findings, by: \.ply)
        return frames.indices.dropFirst().compactMap { ply in
            let frame = frames[ply]
            guard frame.moment != nil || groups[ply] != nil, let move = frame.state.lastMove else { return nil }
            let kinds = TacticalFinding.Kind.allCases.filter { kind in
                groups[ply]?.contains { $0.kind == kind } == true
            }
            return ReplayEntry(ply: ply, move: move, san: frame.san, moment: frame.moment, kinds: kinds)
        }
    }
}
