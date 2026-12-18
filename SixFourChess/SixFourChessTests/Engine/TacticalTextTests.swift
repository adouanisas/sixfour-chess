import Foundation
import Testing

@testable import SixFour

@MainActor
@Suite struct TacticalTextTests {
    @Test(arguments: ["en", "fr", "it"])
    func localizedFindings(_ language: String) throws {
        let url = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let bundle = try #require(Bundle(url: url))
        let words = TacticalText(bundle: bundle)
        let line = try ReplayTimeline.build(notation: ["f3", "e5", "g4", "Nc6"], details: [], result: nil)
        let findings = try ReplayTactics.analyze(line)
        #expect(line.entries(with: findings).map(\.ply) == [3, 4])
        let explanation = words.explanation([try #require(findings.first)])
        let possible = ["en": "Black could have", "fr": "Les Noirs auraient pu", "it": "Il Nero avrebbe potuto"]
        let expected = try #require(possible[language])
        #expect(explanation.contains(expected))
        for side in [PieceColor.white, .black] {
            let move = Move(
                from: Position(row: 1, col: 0), to: Position(row: 0, col: 0),
                piece: Piece(type: .pawn, color: side), promotionType: .knight)
            let capture = Move(
                from: Position(row: 0, col: 3), to: move.to,
                piece: Piece(type: .rook, color: side.opposite),
                capturedPiece: Piece(type: .knight, color: side))
            for kind in TacticalFinding.Kind.allCases {
                let item = TacticalFinding(
                    ply: 1, played: move, kind: kind, threat: kind == .missed ? nil : capture,
                    solution: kind == .exposed ? nil : move)
                let value = words.explanation([item])
                #expect(!value.contains("tactics.") && !words.title(kind).contains("tactics."))
                if kind == .missed {
                    let conditional = [
                        "en": "would be in check", "fr": "aurait été en échec", "it": "sarebbe stato sotto scacco",
                    ]
                    let phrase = try #require(conditional[language])
                    #expect(value.contains(phrase))
                }
                #expect(value.contains("a7") && value.contains("a8"))
                #expect(value.contains(bundle.localizedString(forKey: "piece.knight", value: nil, table: nil).lowercased()))
                #expect(value.contains("d8") == (kind != .missed))
                #expect(value.contains(bundle.localizedString(forKey: "color.\(side.rawValue)", value: nil, table: nil)))
            }
        }
    }

    @Test func oneEntryPerPlyAndStaleResultsIgnored() throws {
        let line = try ReplayTimeline.build(notation: ["e4", "e5", "Qh5", "Nc6", "Qxe5+"], details: [], result: nil)
        let findings = try ReplayTactics.analyze(line)
        let row = try #require(line.entries(with: findings).first { $0.ply == 5 })
        #expect(row.moment?.kind == .check && row.kinds.contains(.exposed))
        var state = AppState.initial
        let first = UUID()
        let next = UUID()
        let reduce = appActionReducer()
        reduce(&state, AppAction.ui(.analyzeReplay(first, line)))
        reduce(&state, AppAction.ui(.analyzeReplay(next, line)))
        reduce(&state, AppAction.ui(.dismissAnalysis(first)))
        appMutationReducer()(&state, ReplayAnalysisResult(id: first, findings: findings))
        #expect(state.uiState.replayAnalysis == ReplayAnalysis(id: next))
        reduce(&state, AppAction.ui(.dismissAnalysis(next)))
        appMutationReducer()(&state, ReplayAnalysisResult(id: next, findings: findings))
        #expect(state.uiState.replayAnalysis == nil)
    }
}

extension TacticalTextTests {
    @Test func summaryCountsDecisionsAndComparisonUsesOriginalBoard() throws {
        let line = try ReplayTimeline.build(notation: ["f3", "e5", "g4", "Nc6"], details: [], result: nil)
        let findings = try ReplayTactics.analyze(line)
        let mate = try #require(findings.first { $0.kind == .missed })
        let allowed = try #require(findings.first { $0.kind == .allowed })
        let second = TacticalFinding(ply: 4, played: mate.played, kind: .exposed, threat: nil, solution: nil)
        let rows = line.entries(with: [mate, second, allowed, mate])
        #expect(rows.map(\.ply) == [3, 4])
        #expect(rows[0].kinds == [.allowed])
        #expect(rows[1].kinds == [.missed, .exposed])
        #expect(ReplayComparison(second, in: line) == nil)
        let pair = try #require(ReplayComparison(mate, in: line))
        let c6 = try #require(Position(notation: "c6"))
        let b8 = try #require(Position(notation: "b8"))
        let h4 = try #require(Position(notation: "h4"))
        #expect(pair.recorded.piece(at: c6)?.type == .knight)
        #expect(pair.alternative.piece(at: c6) == nil)
        #expect(pair.alternative.piece(at: b8)?.type == .knight)
        #expect(pair.alternative.piece(at: h4)?.type == .queen)
        #expect(line.frames[4].state == pair.recorded && line.recordedCount == 4)
    }

    @Test func twoExposedPiecesShareJustOneExample() throws {
        let start = try ChessBoard(fen: "r1r4k/8/8/8/8/8/NRN5/7K w - - 0 1").state
        let line = try ReplayTimeline.build(notation: ["Rb1"], details: [], result: nil, initial: start)
        let findings = try ReplayTactics.analyze(line)
        #expect(findings.map(\.kind) == [.exposed, .exposed])
        let text = TacticalText()
        let explanation = text.explanation(findings)
        #expect(explanation.contains("a2") && explanation.contains("c2"))
        let examples = text.examples(findings)
        try #require(examples.count == 1)
        let solution = try #require(examples.first?.solution)
        #expect(explanation.components(separatedBy: text.path(solution)).count == 2)
        #expect(line.entries(with: findings).map(\.kinds) == [[.exposed]])
    }

    @Test func comparisonHandlesPromotion() throws {
        let start = try ChessBoard(fen: "7k/1P4pp/8/8/8/8/8/4K3 w - - 0 1").state
        let line = try ReplayTimeline.build(notation: ["Ke2"], details: [], result: nil, initial: start)
        let findings = try ReplayTactics.analyze(line)
        let mate = try #require(findings.first { $0.kind == .missed })
        let pair = try #require(ReplayComparison(mate, in: line))
        #expect(pair.alternative.isCheckmate(for: .black))
        #expect(pair.alternative.piece(at: pair.solution.to)?.type == .queen)
        #expect(pair.recorded.piece(at: pair.solution.from)?.type == .pawn)
    }
}
