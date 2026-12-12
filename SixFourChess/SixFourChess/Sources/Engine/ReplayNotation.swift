import Foundation

/// Match the notation to moves generated from the current position. This avoids
/// accepting ambiguous SAN or trusting flags, timestamps and hashes from an archive.
nonisolated struct ReplayNotation {
    let move: Move
    let base: String
    let suffix: String

    static func resolve(_ text: String, detail: Move?, legal: [Move], state: ChessState) -> Self? {
        guard !text.isEmpty, text.utf8.count <= 32 else { return nil }
        var token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = token.last == "+" || token.last == "#" ? String(token.removeLast()) : ""
        if token == "0-0" || token == "0-0-0" {
            token = token.replacingOccurrences(of: "0", with: "O")
        }
        var match: Self?
        for move in legal {
            if let detail, !matches(detail, move) { continue }
            let long = AlgebraicNotationParser.toAlgebraic(move: move, state: state)
            let short = san(move, long: long, legal: legal)
            guard token == long || token == short || matchesPawnLAN(token, move: move, long: long) else {
                continue
            }
            guard match == nil else { return nil }
            match = Self(move: move, base: short, suffix: suffix)
        }
        return match
    }

    private static func matches(_ stored: Move, _ legal: Move) -> Bool {
        stored.from == legal.from && stored.to == legal.to &&
            stored.piece.color == legal.piece.color && stored.piece.type == legal.piece.type &&
            stored.capturedPiece?.type == legal.capturedPiece?.type &&
            stored.capturedPiece?.color == legal.capturedPiece?.color &&
            stored.promotionType == legal.promotionType &&
            stored.isEnPassant == legal.isEnPassant && stored.isCastling == legal.isCastling
    }

    // Some historical games include the pawn's entire starting square and omit '='.
    private static func matchesPawnLAN(_ token: String, move: Move, long: String) -> Bool {
        guard move.piece.type == .pawn else { return false }
        let tail = move.capturedPiece == nil ? long : String(long.dropFirst())
        let full = move.from.notation + tail
        return token == full || (move.promotionType != nil && token == full.replacingOccurrences(of: "=", with: ""))
    }

    private static func san(_ move: Move, long: String, legal: [Move]) -> String {
        guard !move.isCastling, move.piece.type != .pawn else { return long }
        // LAN for a piece begins with its letter and two-character origin.
        let alternatives = legal.filter {
            $0.from != move.from && $0.piece.type == move.piece.type && $0.to == move.to
        }
        var origin = ""
        if !alternatives.isEmpty {
            if !alternatives.contains(where: { $0.from.col == move.from.col }) {
                origin = String(move.from.notation.prefix(1))
            } else if !alternatives.contains(where: { $0.from.row == move.from.row }) {
                origin = String(move.from.notation.suffix(1))
            } else {
                origin = move.from.notation
            }
        }
        return String(long.prefix(1)) + origin + String(long.dropFirst(3))
    }
}
