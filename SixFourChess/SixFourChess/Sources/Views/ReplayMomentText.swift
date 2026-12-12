import Foundation

@MainActor
extension ReplayMoment {
    var title: String { ReplayMomentText(self).title }
    var explanation: String { ReplayMomentText(self).explanation }
    var sideName: String { ReplayMomentText(self).sideName }
    var accessibilityLabel: String { ReplayMomentText(self).accessibilityLabel }
}

/// Translates facts from the replay without interpreting notation or changing the app language.
@MainActor
struct ReplayMomentText {
    private let moment: ReplayMoment
    private let bundle: Bundle

    init(_ moment: ReplayMoment, bundle: Bundle = .main) {
        self.moment = moment
        self.bundle = bundle
    }

    private var move: Move { moment.move }
    private var opponent: String { move.piece.color.opposite.rawValue }

    var sideName: String { text("color.\(move.piece.color.rawValue)") }

    var title: String {
        switch moment.kind {
        case .checkmate: text("rule.checkmate")
        case .stalemate: text("moveComment.stalemate")
        case .repetition: text("moveComment.drawRepetition")
        case .fiftyMoves: text("rule.fiftyMoves")
        case .check: text(move.capturedPiece != nil || move.isEnPassant ? "replay.checkCapture" : "replay.check")
        case .promotion: text("replay.promotion")
        case .enPassant: text("replay.enPassant")
        case .kingSideCastle: text("replay.kingSideCastle")
        case .queenSideCastle: text("replay.queenSideCastle")
        }
    }

    var accessibilityLabel: String {
        let piece = text("piece.\(move.piece.type.rawValue)")
        let path = text("replay.path", piece, move.from.notation, move.to.notation)
        return text("replay.entry", text("replay.move", moment.ply), sideName, path, title)
    }

    var explanation: String {
        var sentences: [String] = []
        if let action { sentences.append(action) }

        // A draw can coincide with check. Only ask for a reply if play continues.
        switch moment.kind {
        case .checkmate:
            sentences.append(text("replay.mate.\(opponent)"))
        case .stalemate:
            sentences.append(text("replay.stalemate.\(opponent)"))
        case .repetition, .fiftyMoves:
            if moment.isCheck { sentences.append(text("replay.inCheck.\(opponent)")) }
            sentences.append(text(moment.kind == .repetition ? "replay.repetition" : "replay.fiftyMoves"))
        case .check:
            if !moment.isDirectCheck && !move.isCastling {
                sentences.append(text("replay.discovered"))
            }
            sentences.append(text("replay.reply.\(opponent)"))
        case .promotion, .enPassant, .kingSideCastle, .queenSideCastle:
            break
        }
        return sentences.joined(separator: " ")
    }

    private var action: String? {
        // Whole noun phrases preserve articles, gender and word order in all three languages.
        let piece = text("replay.piece.\(move.piece.color.rawValue).\(move.piece.type.rawValue)")
        let to = move.to.notation
        if move.isCastling {
            let kingSide = move.to.col > move.from.col
            let rookFrom = Position(row: move.from.row, col: kingSide ? 7 : 0)
            let rookTo = Position(row: move.from.row, col: kingSide ? 5 : 3)
            return text("replay.castle", piece, move.from.notation, to, rookFrom.notation, rookTo.notation)
        }
        if move.isEnPassant {
            let captured = Position(row: move.from.row, col: move.to.col)
            return text("replay.takeEnPassant", piece, to, captured.notation)
        }
        let target = move.capturedPiece.map { text("replay.target.\($0.type.rawValue)") }
        if let type = move.promotionType {
            let promoted = text("piece.\(type.rawValue)").lowercased()
            if let target { return text("replay.takeAndPromote", piece, target, to, promoted) }
            return text("replay.promote", piece, to, promoted)
        }
        if let target {
            let givesCheck = moment.kind == .check && moment.isDirectCheck
            return text(givesCheck ? "replay.takeAndCheck" : "replay.take", piece, target, to)
        }
        guard moment.kind == .check else { return nil }
        return text(moment.isDirectCheck ? "replay.moveAndCheck" : "replay.movePiece", piece, to)
    }

    private func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
