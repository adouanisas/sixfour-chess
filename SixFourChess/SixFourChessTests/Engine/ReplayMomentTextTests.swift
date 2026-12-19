import Foundation
import Testing

@testable import SixFour

@MainActor
@Suite struct ReplayMomentTextTests {
    private func text(_ moment: ReplayMoment, _ language: String) throws -> ReplayMomentText {
        let url = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        return ReplayMomentText(moment, bundle: try #require(Bundle(url: url)))
    }

    @Test func demoCaptureAndMate() throws {
        let capture = Move(
            from: pos("c4"), to: pos("f7"), piece: Piece(type: .bishop, color: .white),
            capturedPiece: Piece(type: .pawn, color: .black)
        )
        let check = ReplayMoment(
            ply: 11, move: capture, san: "Bxf7+", kind: .check, isCheck: true, isDirectCheck: true
        )
        let knight = Move(from: pos("c3"), to: pos("d5"), piece: Piece(type: .knight, color: .white))
        let mate = ReplayMoment(
            ply: 13, move: knight, san: "Nd5#", kind: .checkmate, isCheck: true, isDirectCheck: true
        )

        let french = try text(check, "fr")
        #expect(french.accessibilityLabel == "Coup 11, Blancs, Fou de c4 à f7, Échec avec prise")
        #expect(french.explanation == "Le fou blanc prend le pion en f7 et donne échec. Les Noirs doivent parer l’échec.")
        let final = try text(mate, "fr")
        #expect(final.title == "Échec et mat")
        #expect(final.explanation == "Le roi noir est en échec et aucun coup légal ne peut le sauver. C’est mat.")
        #expect(check.accessibilityLabel.contains(check.sideName))
        #expect(!check.accessibilityLabel.contains(check.explanation))

        let english = try text(check, "en")
        let italian = try text(check, "it")
        #expect(english.accessibilityLabel == "Move 11, White, Bishop from c4 to f7, Capture with check")
        #expect(english.explanation == "The white bishop captures the pawn on f7 and gives check. Black must get out of check.")
        #expect(italian.accessibilityLabel == "Mossa 11, Bianco, Alfiere da c4 a f7, Cattura con scacco")
        #expect(italian.explanation == "L’alfiere bianco cattura il pedone in f7 e dà scacco. Il Nero deve parare lo scacco.")
    }

    @Test func blackCaptureAndUnderpromotionWithCheck() throws {
        let move = Move(
            from: pos("e2"), to: pos("d1"), piece: Piece(type: .pawn, color: .black),
            capturedPiece: Piece(type: .rook, color: .white), promotionType: .knight
        )
        let check = ReplayMoment(
            ply: 52, move: move, san: "exd1=N+", kind: .check, isCheck: true, isDirectCheck: true
        )
        let french = try text(check, "fr")
        let english = try text(check, "en")
        let italian = try text(check, "it")
        #expect(french.sideName == "Noirs")
        #expect(
            french.explanation == "Le pion noir prend la tour en d1 et est promu en cavalier. Les Blancs doivent parer l’échec.")
        #expect(
            english.explanation == "The black pawn captures the rook on d1 and promotes to a knight. White must get out of check."
        )
        #expect(
            italian.explanation
                == "Il pedone nero cattura la torre in d1 e viene promosso a cavallo. Il Bianco deve parare lo scacco.")
    }

    @Test func discoveredCheckDoesNotCreditTheCapturingPiece() throws {
        let move = Move(
            from: pos("e5"), to: pos("d6"), piece: Piece(type: .pawn, color: .white),
            capturedPiece: Piece(type: .pawn, color: .black), isEnPassant: true
        )
        let check = ReplayMoment(
            ply: 17, move: move, san: "exd6+", kind: .check, isCheck: true, isDirectCheck: false
        )
        let french = try text(check, "fr")
        #expect(
            french.explanation == "Le pion blanc va en d6 et prend en passant le pion qui se trouvait en d5. "
                + "Ce coup permet à une autre pièce de donner échec. Les Noirs doivent parer l’échec.")
        for language in ["en", "it"] {
            let translated = try text(check, language)
            #expect(translated.explanation.contains("d6"))
            #expect(translated.explanation.contains("d5"))
            #expect(!translated.explanation.contains("replay."))
        }
    }

    @Test func castlingKeepsBothPathsEvenWithCheck() throws {
        let short = Move(from: pos("e8"), to: pos("g8"), piece: Piece(type: .king, color: .black), isCastling: true)
        let long = Move(from: pos("e1"), to: pos("c1"), piece: Piece(type: .king, color: .white), isCastling: true)
        let kingSide = ReplayMoment(
            ply: 8, move: short, san: "O-O", kind: .kingSideCastle, isCheck: false, isDirectCheck: false
        )
        let queenSide = ReplayMoment(
            ply: 15, move: long, san: "O-O-O+", kind: .check, isCheck: true, isDirectCheck: false
        )
        let black = try text(kingSide, "fr")
        let white = try text(queenSide, "fr")
        #expect(black.title == "Petit roque")
        #expect(black.explanation == "Le roi noir passe de e8 à g8 et la tour de h8 à f8.")
        #expect(white.title == "Échec")
        #expect(white.explanation == "Le roi blanc passe de e1 à c1 et la tour de a1 à d1. Les Noirs doivent parer l’échec.")
    }

    @Test func terminalPositionsDoNotAskForAReply() throws {
        let move = Move(from: pos("a1"), to: pos("a8"), piece: Piece(type: .rook, color: .white))
        let stalemate = ReplayMoment(
            ply: 99, move: move, san: "Ra8", kind: .stalemate, isCheck: false, isDirectCheck: false
        )
        let french = try text(stalemate, "fr")
        #expect(
            french.explanation
                == "Le roi noir n’est pas en échec et les Noirs n’ont aucun coup légal. La partie est nulle par pat.")
        for kind in [ReplayMoment.Kind.repetition, .fiftyMoves] {
            let draw = ReplayMoment(ply: 101, move: move, san: "Ra8+", kind: kind, isCheck: true, isDirectCheck: true)
            let translated = try text(draw, "fr")
            #expect(translated.explanation.hasPrefix("Le roi noir est en échec."))
            #expect(translated.explanation.contains(kind == .repetition ? "trois fois" : "50 coups"))
            #expect(!translated.explanation.contains("doivent parer"))
        }
    }
}
