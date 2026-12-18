import Foundation

/// Represents a position on the board, using 0-7 for row and column.
/// `nonisolated`: pure value type (two `Int`s) used from every actor.
nonisolated struct Position: Codable, Equatable, Hashable, Sendable {
    let row: Int
    let col: Int

    nonisolated init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        row = try container.decode(Int.self, forKey: .row)
        col = try container.decode(Int.self, forKey: .col)
        // Move generation uses off-board offsets, but stored positions must be real squares.
        guard isValid else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath, debugDescription: "Expected board coordinates in 0...7"
                ))
        }
    }

    nonisolated init?(notation: String) {
        guard notation.count == 2,
            let colChar = notation.first,
            let rowChar = notation.last,
            let col = "abcdefgh".firstIndex(of: colChar),
            let row = Int(String(rowChar)), (1...8).contains(row)
        else {
            return nil
        }
        self.col = "abcdefgh".distance(from: "abcdefgh".startIndex, to: col)
        self.row = 8 - row
    }

    nonisolated var isValid: Bool {
        row >= 0 && row < 8 && col >= 0 && col < 8
    }

    nonisolated var notation: String {
        let colChar = "abcdefgh"["abcdefgh".index("abcdefgh".startIndex, offsetBy: col)]
        let rowNum = 8 - row
        return "\(colChar)\(rowNum)"
    }

    nonisolated func offset(row: Int, col: Int) -> Position {
        Position(row: self.row + row, col: self.col + col)
    }
}
