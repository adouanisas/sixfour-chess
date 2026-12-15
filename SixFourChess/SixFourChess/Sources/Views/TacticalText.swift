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

    func explanation(_ finding: TacticalFinding) -> String {
        let side = finding.side.rawValue
        let opponent = finding.side.opposite.rawValue
        var parts = [text("tactics.played", text("color.\(side)"), path(finding.played))]
        if let threat = finding.threat {
            if finding.kind == .allowed {
                parts.append(text("tactics.mate.\(opponent)", path(threat)))
            } else if let victim = threat.capturedPiece, let square = finding.exposedSquare {
                parts.append(text("tactics.capture.\(opponent)", text("replay.target.\(victim.type.rawValue)"),
                                  square.notation, path(threat)))
            }
        }
        if let move = finding.solution {
            parts.append(text("tactics.example", path(move)))
            parts.append(text(finding.kind == .missed ? "replay.mate.\(opponent)" : "tactics.effect.\(finding.kind.rawValue)"))
        }
        return parts.joined(separator: " ")
    }

    private func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
