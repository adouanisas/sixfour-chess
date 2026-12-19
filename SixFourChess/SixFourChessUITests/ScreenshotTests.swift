//
//  ScreenshotTests.swift
//  SixFourChessAppUITests
//
//  Generates App Store screenshots for 3 languages (EN, FR, IT).
//  Use the iPhone 14 Plus simulator for the 6.5-inch App Store format.
//
//  Usage:
//    xcodebuild test \
//      -project SixFourChess.xcodeproj \
//      -scheme SixFourChessUITests \
//      -destination "platform=iOS Simulator,name=iPhone 14 Plus,OS=18.5" \
//      -only-testing:SixFourChessAppUITests/ScreenshotTests \
//      -resultBundlePath ./screenshots.xcresult
//

import UIKit
import XCTest

final class ScreenshotTests: XCTestCase {

    private let languages: [(code: String, locale: String, castle: String, firstReason: String)] = [
        ("en", "en_US", "Short castle (O-O)", "Moves the king to safety"),
        ("fr", "fr_FR", "Petit roque (O-O)", "Met le roi en sécurité"),
        ("it", "it_IT", "Arrocco corto (O-O)", "Mette il re al sicuro"),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp(language: String, locale: String, scenario: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["--uitesting"]
        app.launchArguments += ["--screenshot-scenario", scenario]
        app.launchArguments += ["-AppleLanguages", "(\(language))"]
        app.launchArguments += ["-AppleLocale", locale]
        app.launch()
        return app
    }

    @MainActor
    private func takeScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// On iPhone Duo, the pinned button is hosted in a separate toolbar.
    @MainActor
    private func tapSettingsButton(_ app: XCUIApplication) {
        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Settings button should exist")
        settingsButton.tap()
    }

    @MainActor
    private func revealRow(_ row: XCUIElement, in app: XCUIApplication) {
        if UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory {
            // Both Settings and the history list create their rows lazily.
            for _ in 0..<4 {
                if row.waitForExistence(timeout: 1) && row.isHittable { break }
                app.swipeUp()
            }
        }
    }

    @MainActor
    private func revealHistoryLink(in app: XCUIApplication) -> XCUIElement {
        let link = app.descendants(matching: .any)["playedGamesHistoryLink"]
        revealRow(link, in: app)
        return link
    }

    // MARK: - Screenshot 1: Game Board

    @MainActor
    func testGameBoard() throws {
        for lang in languages {
            let app = launchApp(language: lang.code, locale: lang.locale, scenario: "board")

            // Wait for the chess board to appear (AI mode is the default)
            let board = app.otherElements["chessBoardView"]
            XCTAssertTrue(board.waitForExistence(timeout: 10), "Chess board should appear for \(lang.code)")

            Thread.sleep(forTimeInterval: 1.0)

            takeScreenshot(app, name: "\(lang.code)_01_GameBoard")
            try app.performAccessibilityAudit(for: .textClipped)
            let size = UIApplication.shared.preferredContentSizeCategory
            if size == .extraExtraLarge && app.frame.width >= 390 && app.frame.height >= 844 {
                let hint = app.buttons["hintButton"]
                for id in ["newGameButton", "historyButton"] {
                    let button = app.buttons[id]
                    XCTAssertEqual(button.frame.midY, hint.frame.midY, accuracy: 1)
                    XCTAssertTrue(button.isHittable && app.frame.contains(button.frame))
                }
            }
            if size == .extraExtraLarge || size == .extraExtraExtraLarge || size.isAccessibilityCategory {
                let history = app.buttons["historyButton"]
                for _ in 0..<4 {
                    if history.isHittable { break }
                    app.swipeUp()
                }
                for identifier in ["hintButton", "newGameButton", "historyButton"] {
                    let button = app.buttons[identifier]
                    XCTAssertTrue(button.isHittable, identifier)
                    XCTAssertTrue(app.frame.contains(button.frame), identifier)
                }
                takeScreenshot(app, name: "\(lang.code)_GameControls")
                try app.performAccessibilityAudit(for: .textClipped)
            }
            app.terminate()
        }
    }

    @MainActor
    func testBoardStaysInPlaceDuringCaptureAndReply() throws {
        let app = launchApp(language: "en", locale: "en_US", scenario: "board")
        defer { app.terminate() }
        let board = app.otherElements["chessBoardView"]
        XCTAssertTrue(board.waitForExistence(timeout: 10))
        let squares = app.descendants(matching: .any)
        // The board identifier is inherited by every square. Track a fixed coordinate.
        let anchor = squares.matching(NSPredicate(format: "label BEGINSWITH %@", "Square d5, ")).firstMatch
        XCTAssertTrue(anchor.exists)
        let initial = anchor.frame
        XCTAssertGreaterThan(initial.width, 0)
        func square(_ label: String) -> XCUIElement {
            squares.matching(NSPredicate(format: "label == %@", label)).firstMatch
        }
        let bishop = square("Square a4, White Bishop")
        XCTAssertTrue(bishop.waitForExistence(timeout: 5))
        bishop.tap()
        let knight = square("Square c6, Black Knight")
        XCTAssertTrue(knight.exists)
        knight.tap()

        // Check the board itself, independently of the moving piece and the AI's reply.
        let hint = app.buttons["hintButton"]
        let deadline = Date().addingTimeInterval(25)
        repeat {
            XCTAssertEqual(anchor.frame, initial)
            if hint.isEnabled && !knight.exists { break }
            Thread.sleep(forTimeInterval: 0.05)
        } while Date() < deadline
        XCTAssertTrue(hint.isEnabled)
        XCTAssertFalse(bishop.exists)
        XCTAssertFalse(knight.exists)
        XCTAssertEqual(anchor.frame, initial)
    }

    // MARK: - Screenshot 2: Hint System

    @MainActor
    func testHintSystem() throws {
        for lang in languages {
            let app = launchApp(language: lang.code, locale: lang.locale, scenario: "hint")

            let suggestion = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", lang.castle)).firstMatch
            XCTAssertTrue(suggestion.waitForExistence(timeout: 10), "Missing castling suggestion for \(lang.code)")
            let firstReason = app.staticTexts.matching(NSPredicate(format: "label == %@", lang.firstReason)).firstMatch
            XCTAssertTrue(firstReason.waitForExistence(timeout: 5), "Missing localized hint for \(lang.code)")
            XCTAssertTrue(suggestion.isHittable, "Suggested move is offscreen for \(lang.code)")
            XCTAssertTrue(firstReason.isHittable, "First hint is offscreen for \(lang.code)")

            takeScreenshot(app, name: "\(lang.code)_02_HintSystem")
            app.terminate()
        }
    }

    // MARK: - Screenshot 3: Settings

    @MainActor
    func testSettings() throws {
        for lang in languages {
            let app = launchApp(language: lang.code, locale: lang.locale, scenario: "settings")

            let board = app.otherElements["chessBoardView"]
            XCTAssertTrue(board.waitForExistence(timeout: 10), "Chess board should appear for \(lang.code)")

            tapSettingsButton(app)
            let historyLink = revealHistoryLink(in: app)
            XCTAssertTrue(historyLink.waitForExistence(timeout: 5), "Settings should open for \(lang.code)")

            takeScreenshot(app, name: "\(lang.code)_03_Settings")

            app.terminate()
        }
    }

    // MARK: - Screenshot 4: Played Games History

    private struct HistoryLabels {
        let whiteWin: String
        let blackWin: String
        let draw: String
        let secondMove: String
        let replayProgress: String
        let replayExplanation: String
    }

    private let historyLabels = [
        "en": HistoryLabels(
            whiteWin: "Checkmate! White won", blackWin: "Checkmate! Black won",
            draw: "Draw! Threefold repetition", secondMove: "Move 2 of 13", replayProgress: "Move 11 of 13",
            replayExplanation: "The white bishop captures the pawn on f7 and gives check. Black must get out of check."
        ),
        "fr": HistoryLabels(
            whiteWin: "Échec et mat ! Les blancs ont gagné", blackWin: "Échec et mat ! Les noirs ont gagné",
            draw: "Match nul ! Répétition triple de la position", secondMove: "Coup 2 sur 13", replayProgress: "Coup 11 sur 13",
            replayExplanation: "Le fou blanc prend le pion en f7 et donne échec. Les Noirs doivent parer l’échec."
        ),
        "it": HistoryLabels(
            whiteWin: "Scacco matto! Il bianco ha vinto", blackWin: "Scacco matto! Il nero ha vinto",
            draw: "Patta! Ripetizione tripla della posizione", secondMove: "Mossa 2 di 13", replayProgress: "Mossa 11 di 13",
            replayExplanation: "L’alfiere bianco cattura il pedone in f7 e dà scacco. Il Nero deve parare lo scacco."
        ),
    ]

    @MainActor
    func testPlayedGamesHistory() throws {
        for lang in languages {
            let app = launchApp(language: lang.code, locale: lang.locale, scenario: "history")

            let board = app.otherElements["chessBoardView"]
            XCTAssertTrue(board.waitForExistence(timeout: 10), "Chess board should appear for \(lang.code)")

            tapSettingsButton(app)
            let historyLink = revealHistoryLink(in: app)
            XCTAssertTrue(historyLink.waitForExistence(timeout: 5), "Played games history link should exist for \(lang.code)")
            historyLink.tap()

            let labels = try XCTUnwrap(historyLabels[lang.code])
            for result in [labels.whiteWin, labels.blackWin, labels.draw] {
                // A NavigationLink may combine the result and date into a single label.
                let row = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label CONTAINS %@", result)).firstMatch
                revealRow(row, in: app)
                XCTAssertTrue(row.waitForExistence(timeout: 5), "Missing result: \(result)")
            }
            takeScreenshot(app, name: "\(lang.code)_04_PlayedGames")
            app.terminate()
        }
    }

    // MARK: - Screenshot 5: Replay

    @MainActor
    private func openReplay(language: String, locale: String, scenario: String = "replay") -> XCUIApplication {
        let app = launchApp(language: language, locale: locale, scenario: scenario)
        XCTAssertTrue(app.otherElements["chessBoardView"].waitForExistence(timeout: 10))
        tapSettingsButton(app)
        let history = revealHistoryLink(in: app)
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        let game = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "playedGameRow_")).firstMatch
        XCTAssertTrue(game.waitForExistence(timeout: 5))
        game.tap()
        XCTAssertTrue(app.buttons["replay_moments"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    private func showCheck(_ app: XCUIApplication, labels: HistoryLabels) {
        let check = app.buttons["replay_moment_11"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        check.tap()
        let progress = app.staticTexts[labels.replayProgress]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        let explanation = app.staticTexts["replay_explanation"]
        XCTAssertEqual(app.staticTexts["replay_notation"].label, "Bxf7+")
        XCTAssertEqual(explanation.label, labels.replayExplanation)
        if UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory {
            // Replay anchors the explanation, not the counter, at accessibility sizes.
            let next = app.buttons["replay_chevron.forward"]
            XCTAssertTrue(next.isHittable && explanation.isHittable)
            XCTAssertGreaterThanOrEqual(explanation.frame.minY, app.navigationBars.firstMatch.frame.maxY - 2)
            XCTAssertLessThan(explanation.frame.minY + 44, next.frame.minY)
            if !progress.isHittable && progress.frame.minY < explanation.frame.minY {
                let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24))
                let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.57))
                top.press(forDuration: 0.15, thenDragTo: bottom, withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            XCTAssertTrue(next.isHittable)
        }
        XCTAssertTrue(progress.isHittable && explanation.isHittable)
    }

    @MainActor
    func testReplay() throws {
        for lang in languages {
            let app = openReplay(language: lang.code, locale: lang.locale)
            let labels = try XCTUnwrap(historyLabels[lang.code])
            XCTAssertTrue(app.staticTexts[labels.whiteWin].waitForExistence(timeout: 5))
            let next = app.buttons["replay_chevron.forward"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
            next.tap()
            let secondMove = app.staticTexts[labels.secondMove]
            XCTAssertTrue(secondMove.waitForExistence(timeout: 5))
            XCTAssertTrue(secondMove.isHittable)
            app.buttons["replay_moments"].tap()
            showCheck(app, labels: labels)
            takeScreenshot(app, name: "\(lang.code)_05_Replay")
            app.terminate()
        }
    }

    // XCTest can sample a scrolled label against the fixed toolbar covering it.
    // Keep every visible failure. Recheck covered text in another fully visible position.
    @MainActor
    private func auditReplay(_ app: XCUIApplication) throws {
        guard UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory else {
            try app.performAccessibilityAudit()
            return
        }

        let scroll = app.scrollViews.firstMatch
        let notation = app.staticTexts["replay_notation"]
        XCTAssertTrue(notation.waitForExistence(timeout: 5))
        let top = app.navigationBars.firstMatch.frame.maxY
        let viewport = scroll.frame.intersection(
            CGRect(
                x: 0, y: top, width: app.frame.width, height: app.frame.height - top
            ))
        struct Sample {
            let visible: CGRect
            let origin: CGFloat
            let image: UIImage
            let content: XCUIElementSnapshot
        }
        var samples: [Sample] = []
        var covered: [(label: String, frame: CGRect, axis: Bool)] = []

        func audit(_ types: XCUIAccessibilityAuditType) throws {
            // Express all frames relative to the notation in the same scroll content.
            let origin = notation.frame.minY
            let visible = viewport.offsetBy(dx: 0, dy: -origin)
            if let last = samples.last {
                XCTAssertTrue(last.visible.intersects(visible), "Missing part of the replay")
            }
            let image = app.screenshot().image
            let content = try scroll.snapshot()
            try app.performAccessibilityAudit(for: types) { issue in
                guard issue.auditType == .contrast, let text = issue.element,
                    text.elementType == .staticText
                else { return false }
                let rect = text.frame.offsetBy(dx: 0, dy: -origin)
                guard !rect.isEmpty else { return false }
                // The printed axes are intentionally hidden from the accessibility tree.
                let label = text.label
                let axis =
                    text.identifier == "chessBoardView" && label.count == 1
                    && "abcdefgh12345678".contains(label)
                guard !label.isEmpty else { return false }
                let overlap = text.frame.intersection(viewport)
                if !overlap.isNull {
                    // A sliver of the white gutter can be exposed below the navigation bar.
                    guard axis, overlap.height < text.frame.height / 4,
                        let pixels = try? self.grayLevels(in: overlap, image: image),
                        let darkest = pixels.first, darkest > 235
                    else { return false }
                }
                covered.append((label, rect, axis))
                return true
            }
            XCTAssertEqual(notation.frame.minY, origin, accuracy: 1)
            samples.append(Sample(visible: visible, origin: origin, image: image, content: content))
        }

        try audit(.all)
        // Overlap viewports so labels straddling a boundary get a full reading.
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: viewport.midX, dy: viewport.maxY - 24))
        let end = start.withOffset(CGVector(dx: 0, dy: -viewport.height * 0.65))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        try audit(.contrast)
        scroll.swipeUp()
        try audit(.contrast)
        XCTAssertTrue(viewport.contains(app.buttons["replay_moments"].frame))
        for (label, frame, axis) in covered {
            let sample = try XCTUnwrap(
                samples.first { $0.visible.contains(frame) },
                "Contrast not verified for \(label)")
            let rect = frame.offsetBy(dx: 0, dy: sample.origin)
            if !axis {
                func matches(_ item: XCUIElementSnapshot) -> Bool {
                    if item.label == label && item.frame.insetBy(dx: -1, dy: -1).contains(rect) { return true }
                    return item.children.contains { matches($0) }
                }
                XCTAssertTrue(matches(sample.content), "Could not locate replay text \(label)")
            }
            // Sample the interior so a border or adjacent icon cannot supply the contrast.
            let inner = rect.insetBy(dx: rect.width * 0.12, dy: rect.height * 0.12)
            let values = try grayLevels(in: inner, image: sample.image)
            let tail = values.count / 20
            let low = Double(values[tail]) / 255
            let high = Double(values[values.count - 1 - tail]) / 255
            let ratio = (high + 0.05) / (low + 0.05)
            print("Visible contrast", label, ratio)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "Contrast for \(label)")
        }
    }

    @MainActor
    private func grayLevels(in rect: CGRect, image: UIImage) throws -> [UInt8] {
        let pixels = rect.applying(CGAffineTransform(scaleX: image.scale, y: image.scale)).integral
        let crop = try XCTUnwrap(image.cgImage?.cropping(to: pixels))
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.linearGray))
        let context = try XCTUnwrap(
            CGContext(
                data: nil, width: crop.width, height: crop.height, bitsPerComponent: 8,
                bytesPerRow: crop.width, space: space, bitmapInfo: CGImageAlphaInfo.none.rawValue
            ))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return withExtendedLifetime(context) {
            UnsafeBufferPointer(start: data, count: crop.width * crop.height).sorted()
        }
    }

    @MainActor
    func testTactics() throws {
        for lang in languages {
            let app = openReplay(language: lang.code, locale: lang.locale, scenario: "tactics")
            try auditReplay(app)
            app.buttons["replay_moments"].tap()
            let analyze = app.buttons["tactics_analyze"]
            revealRow(analyze, in: app)
            XCTAssertTrue(analyze.waitForExistence(timeout: 5))
            analyze.tap()
            let allowed = app.buttons["replay_moment_3"]
            let missed = app.buttons["replay_moment_4"]
            XCTAssertTrue(allowed.waitForExistence(timeout: 10))
            revealRow(missed, in: app)
            XCTAssertTrue(missed.waitForExistence(timeout: 5))
            let summary = app.buttons["tactics_summary"]
            if !summary.isHittable { app.swipeDown() }
            XCTAssertTrue(summary.waitForExistence(timeout: 5))
            try app.performAccessibilityAudit()
            summary.tap()
            let category = app.buttons["tactics_black_missed"]
            revealRow(category, in: app)
            XCTAssertTrue(category.waitForExistence(timeout: 5))
            XCTAssertTrue(category.label.contains("1"))
            try app.performAccessibilityAudit()
            category.tap()
            let jump = app.buttons["tactics_jump_4"]
            XCTAssertTrue(jump.waitForExistence(timeout: 5))
            jump.tap()
            let detail = app.descendants(matching: .any)["tactics_explanation"]
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            XCTAssertTrue(detail.label.contains("h4"))
            XCTAssertEqual(app.staticTexts["replay_notation"].label, "Nc6")
            let compare = app.buttons["tactics_compare_missed"]
            XCTAssertTrue(compare.waitForExistence(timeout: 5))
            let controls = app.buttons["replay_chevron.forward"]
            for _ in 0..<6 {
                if compare.isHittable && compare.frame.midY < controls.frame.minY { break }
                app.scrollViews.firstMatch.swipeUp()
            }
            XCTAssertTrue(compare.isHittable)
            compare.tap()
            let alternative = app.buttons["tactics_alternative"]
            let played = app.buttons["tactics_recorded"]
            XCTAssertTrue(alternative.waitForExistence(timeout: 5))
            XCTAssertTrue(played.isSelected && played.label.contains("c6"))
            XCTAssertTrue(alternative.label.contains("h4"))
            alternative.tap()
            XCTAssertTrue(alternative.isSelected)
            try app.performAccessibilityAudit()
            played.tap()
            XCTAssertTrue(played.isSelected)
            try app.performAccessibilityAudit(for: .contrast)
            alternative.tap()
            app.buttons["tactics_close"].tap()
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["replay_notation"].label, "Nc6")
            app.buttons["replay_chevron.backward"].tap()
            XCTAssertEqual(app.staticTexts["replay_notation"].label, "g4")
            XCTAssertTrue(detail.label.contains("h4"))
            app.terminate()
        }
    }

    @MainActor
    func testGuidedReplay() throws {
        let app = openReplay(language: "fr", locale: "fr_FR")
        defer { app.terminate() }
        let labels = try XCTUnwrap(historyLabels["fr"])
        let list = app.buttons["replay_moments"]
        let start = app.buttons["replay_backward.end.fill"]
        let previous = app.buttons["replay_chevron.backward"]
        let next = app.buttons["replay_chevron.forward"]
        let end = app.buttons["replay_forward.end.fill"]
        let explanation = app.staticTexts["replay_explanation"]
        let notation = app.staticTexts["replay_notation"]

        XCTAssertTrue(app.staticTexts["Coup 0 sur 13"].exists)
        XCTAssertFalse(start.isEnabled || previous.isEnabled || explanation.exists)
        list.tap()
        // The last moment can be lazily loaded below the analysis action.
        revealRow(app.buttons["replay_moment_13"], in: app)
        XCTAssertTrue(app.buttons["replay_moment_13"].waitForExistence(timeout: 5))
        let entries = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "replay_moment_"))
        XCTAssertEqual(entries.allElementsBoundByIndex.map(\.identifier), ["replay_moment_11", "replay_moment_13"])
        XCTAssertEqual(app.buttons["replay_moment_11"].label, "Coup 11, Blancs, Fou de c4 à f7, Échec avec prise")
        app.buttons["replay_close"].tap()
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        XCTAssertFalse(explanation.exists)
        list.tap()
        showCheck(app, labels: labels)
        previous.tap()
        XCTAssertTrue(app.staticTexts["Coup 10 sur 13"].exists)
        XCTAssertFalse(explanation.exists)
        next.tap()
        XCTAssertEqual(explanation.label, labels.replayExplanation)
        next.tap()
        XCTAssertTrue(app.staticTexts["Coup 12 sur 13"].exists)
        XCTAssertEqual(notation.label, "Ke7")
        XCTAssertTrue(app.descendants(matching: .any)["Case e7, Noirs Roi"].exists)
        XCTAssertFalse(explanation.exists)
        next.tap()
        XCTAssertTrue(app.staticTexts["Coup 13 sur 13"].exists)
        XCTAssertEqual(notation.label, "Nd5#")
        XCTAssertEqual(explanation.label, "Le roi noir est en échec et aucun coup légal ne peut le sauver. C’est mat.")
        XCTAssertFalse(next.isEnabled || end.isEnabled)
        previous.tap()
        XCTAssertFalse(explanation.exists)
        previous.tap()
        XCTAssertEqual(explanation.label, labels.replayExplanation)
        start.tap()
        XCTAssertTrue(app.staticTexts["Coup 0 sur 13"].exists)
        XCTAssertFalse(explanation.exists)
    }
}
