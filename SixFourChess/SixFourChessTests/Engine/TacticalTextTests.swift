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
        let explanation = words.explanation(try #require(findings.first))
        let possible = ["en": "Black could have", "fr": "Les Noirs auraient pu", "it": "Il Nero avrebbe potuto"]
        let expected = try #require(possible[language])
        #expect(explanation.contains(expected))
        for side in [PieceColor.white, .black] {
            let move = Move(from: Position(row: 1, col: 0), to: Position(row: 0, col: 0),
                            piece: Piece(type: .pawn, color: side), promotionType: .knight)
            let capture = Move(from: Position(row: 0, col: 3), to: move.to,
                               piece: Piece(type: .rook, color: side.opposite),
                               capturedPiece: Piece(type: .knight, color: side))
            for kind in TacticalFinding.Kind.allCases {
                let item = TacticalFinding(ply: 1, played: move, kind: kind, threat: kind == .missed ? nil : capture,
                                           solution: kind == .exposed ? nil : move)
                let value = words.explanation(item)
                #expect(!value.contains("tactics.") && !words.title(kind).contains("tactics."))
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
