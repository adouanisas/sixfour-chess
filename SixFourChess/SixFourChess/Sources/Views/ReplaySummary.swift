import SwiftUI

struct ReplaySummary: View {
    let entries: [ReplayEntry]
    let partial: Bool
    let select: (Int) -> Void

    var body: some View {
        List {
            if partial {
                Text("tactics.partial".localized)
                    .accessibilityIdentifier("tactics_partial")
            }
            if entries.allSatisfy({ $0.kinds.isEmpty }) {
                Text("tactics.none".localized)
            } else {
                ForEach([PieceColor.white, .black], id: \.self) { side in
                    Section("color.\(side.rawValue)".localized) {
                        ForEach(TacticalFinding.Kind.allCases, id: \.self) { kind in
                            category(side, kind)
                        }
                    }
                }
            }
        }
        .navigationTitle("tactics.summary".localized)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func category(_ side: PieceColor, _ kind: TacticalFinding.Kind) -> some View {
        // Entries already merge all findings for a single decision.
        let moves = entries.filter { $0.move.piece.color == side && $0.kinds.contains(kind) }
        let name = TacticalText().title(kind)
        let label = Text("\(name) · \(moves.count)")
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("color.\(side.rawValue)".localized + ", \(name), \(moves.count)")
        if moves.isEmpty {
            label.foregroundStyle(.secondary)
        } else {
            NavigationLink {
                List(moves) { move in
                    Button { select(move.ply) } label: {
                        VStack(alignment: .leading) {
                            Text("replay.move".localized(with: move.ply))
                            Text(TacticalText().path(move.move)).font(.subheadline)
                        }
                        .multilineTextAlignment(.leading)
                    }
                    .accessibilityLabel(move.accessibilityLabel)
                    .accessibilityIdentifier("tactics_jump_\(move.ply)")
                }
                .navigationTitle(name)
                .navigationBarTitleDisplayMode(.inline)
            } label: {
                label
            }
            .accessibilityIdentifier("tactics_\(side.rawValue)_\(kind.rawValue)")
        }
    }
}

struct ReplayComparisonView<Board: View>: View {
    @Environment(\.dismiss) private var dismiss
    @State private var alternative = false
    let comparison: ReplayComparison
    let board: (ChessState) -> Board

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    line(false)
                    line(true)
                    board(alternative ? comparison.alternative : comparison.recorded)
                }
                .padding()
            }
            .navigationTitle("tactics.compare".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("replay.close".localized, systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("tactics_close")
                }
            }
        }
    }

    private func line(_ showSolution: Bool) -> some View {
        let active = alternative == showSolution
        let key = showSolution ? "alternative" : "recorded"
        let move = showSolution ? comparison.solution : comparison.played
        let path = TacticalText().path(move)
        let title = "tactics.\(key)".localized
        return Button {
            alternative = showSolution
        } label: {
            HStack {
                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(path).font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding()
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityLabel("\(title), \(path)")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("tactics_\(key)")
    }
}
