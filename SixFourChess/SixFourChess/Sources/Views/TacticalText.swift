import Foundation

@MainActor
struct TacticalText {
    let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    func title(_ kind: TacticalFinding.Kind) -> String {
        text("tactics.\(kind.rawValue)")
    }

    func path(_ move: Move) -> String {
        let path = text("replay.path", text("piece.\(move.piece.type.rawValue)"), move.from.notation, move.to.notation)
        if let promotion = move.promotionType {
            return text("tactics.promote", path, text("piece.\(promotion.rawValue)").lowercased())
        }
        if move.isCastling {
            return path + ", " + text(move.to.col > move.from.col ? "replay.kingSideCastle" : "replay.queenSideCastle")
        }
        if move.isEnPassant { return path + ", " + text("replay.enPassant") }
        return path
    }

    /// One decision can expose several pieces or share a solution across categories.
    func examples(_ findings: [TacticalFinding]) -> [TacticalFinding] {
        var seen = Set<String>()
        return findings.filter { finding in
            guard let solution = finding.solution else { return false }
            return seen.insert(solution.notation).inserted
        }
    }

    func explanation(_ findings: [TacticalFinding]) -> String {
        guard let first = findings.first else { return "" }
        let side = first.side.rawValue
        let opponent = first.side.opposite.rawValue
        var parts = [text("tactics.played", text("color.\(side)"), path(first.played))]
        for finding in findings {
            guard let threat = finding.threat else { continue }
            if finding.kind == .allowed {
                parts.append(text("tactics.mate.\(opponent)", path(threat)))
            } else if let victim = threat.capturedPiece, let square = finding.exposedSquare {
                parts.append(
                    text(
                        "tactics.capture.\(opponent)", text("replay.target.\(victim.type.rawValue)"),
                        square.notation, path(threat)))
            }
        }
        for example in examples(findings) {
            guard let move = example.solution else { continue }
            parts.append(text("tactics.example", path(move)))
            for kind in TacticalFinding.Kind.allCases
            where findings.contains(where: {
                $0.kind == kind && $0.solution?.notation == move.notation
            }) {
                parts.append(text(kind == .missed ? "tactics.missed.\(opponent)" : "tactics.effect.\(kind.rawValue)"))
            }
        }
        return parts.joined(separator: " ")
    }

    private func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
