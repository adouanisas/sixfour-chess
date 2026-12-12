import SwiftUI

struct PlayedGameReplayView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @AccessibilityFocusState(for: .voiceOver) private var explanationFocused: Bool

    let game: PlayedGameRecord

    @State private var timeline: ReplayTimeline?
    @State private var loadFailed = false
    @State private var currentPly = 0
    @State private var showingMoments = false
    @State private var jumpedToMoment = false

    private var cardColor: Color {
        AppTheme.cardBackgroundColor(for: colorScheme).opacity(colorScheme == .dark ? 0.9 : 0.86)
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
                .sheet(isPresented: $showingMoments, onDismiss: {
                    guard jumpedToMoment else { return }
                    jumpedToMoment = false
                    scrollToMove(reader)
                    // The explanation is already on screen. Focus is its only announcement.
                    if voiceOverEnabled {
                        explanationFocused = true
                    }
                }) {
                    if let timeline {
                        ReplayMomentsSheet(moments: timeline.moments, currentPly: currentPly) { ply in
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
        .background(GameBackgroundView())
        .navigationTitle("history.played.detail.title".localized)
        .navigationBarTitleDisplayMode(.inline)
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
        if typeSize.isAccessibilitySize, timeline?.frames[currentPly].moment != nil {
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

            Text("history.played.meta".localized(
                with: game.difficulty.localizedName,
                game.finishedAt.formatted(date: .abbreviated, time: .shortened)
            ))
            .font(.caption)
            .themedForeground(colorScheme, secondary: true)

            if let stoppedAt = timeline?.stoppedAt ?? (loadFailed ? 1 : nil) {
                Text(stoppedAt > game.moveHistory.count && !loadFailed
                     ? "replay.missingNotation".localized
                     : "replay.stopped".localized(with: stoppedAt))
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
        let header = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))

        return VStack(alignment: .leading, spacing: 10) {
            header {
                VStack(alignment: .leading, spacing: 4) {
                    Text("history.replay.moveIndex".localized(with: currentPly, count))
                        .font(.subheadline.monospacedDigit())
                        .themedForeground(colorScheme, secondary: true)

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
                .themedAccent(colorScheme)
                .accessibilityIdentifier("replay_moments")
            }

            if let moment = frame.moment {
                Divider()
                Text(moment.explanation)
                    .font(.body)
                    .themedForeground(colorScheme)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("replay_explanation")
                    .accessibilityFocused($explanationFocused)
                    .id("explanation")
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
            .foregroundStyle(disabled
                ? AppTheme.secondaryTextColor(for: colorScheme).opacity(0.5)
                : AppTheme.accentColor(for: colorScheme))
            .background(cardColor, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier("replay_\(icon)")
    }
}

private struct ReplayMomentsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let moments: [ReplayMoment]
    let currentPly: Int
    let select: (Int) -> Void

    var body: some View {
        NavigationStack {
            List {
                if moments.isEmpty {
                    Text("replay.empty".localized)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("replay_empty")
                }

                ForEach(moments) { moment in
                    Button {
                        select(moment.ply)
                    } label: {
                        row(moment)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(moment.accessibilityLabel)
                    .accessibilityAddTraits(moment.ply == currentPly ? .isSelected : [])
                    .accessibilityIdentifier("replay_moment_\(moment.ply)")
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
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
    }

    private func row(_ moment: ReplayMoment) -> some View {
        let details = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))

        return HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("\("replay.move".localized(with: moment.ply)) · \(moment.sideName)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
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
