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

import XCTest

final class ScreenshotTests: XCTestCase {

    private let languages: [(code: String, locale: String, castle: String, firstReason: String)] = [
        ("en", "en_US", "Short castle (O-O)", "Puts the king to safety"),
        ("fr", "fr_FR", "Petit roque (O-O)", "Met le roi en sécurité"),
        ("it", "it_IT", "Arrocco corto (O-O)", "Mette il re al sicuro")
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

    /// Find the settings button in the navigation bar.
    @MainActor
    private func tapSettingsButton(_ app: XCUIApplication) {
        let settingsButton = app.navigationBars.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Settings button should exist")
        settingsButton.tap()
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
            app.terminate()
        }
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
            let historyLink = app.descendants(matching: .any)["playedGamesHistoryLink"]
            XCTAssertTrue(historyLink.waitForExistence(timeout: 5), "Settings should open for \(lang.code)")

            takeScreenshot(app, name: "\(lang.code)_03_Settings")

            app.terminate()
        }
    }

    // MARK: - Screenshot 4: Played Games History

    @MainActor
    func testPlayedGamesHistory() throws {
        for lang in languages {
            let app = launchApp(language: lang.code, locale: lang.locale, scenario: "history")

            let board = app.otherElements["chessBoardView"]
            XCTAssertTrue(board.waitForExistence(timeout: 10), "Chess board should appear for \(lang.code)")

            tapSettingsButton(app)
            let historyLink = app.descendants(matching: .any)["playedGamesHistoryLink"]
            XCTAssertTrue(historyLink.waitForExistence(timeout: 5), "Played games history link should exist for \(lang.code)")
            historyLink.tap()

            Thread.sleep(forTimeInterval: 1.0)

            takeScreenshot(app, name: "\(lang.code)_04_PlayedGames")
            app.terminate()
        }
    }

    // MARK: - Screenshot 5: Replay

    @MainActor
    func testReplay() throws {
        for lang in languages {
            let app = launchApp(language: lang.code, locale: lang.locale, scenario: "replay")

            let board = app.otherElements["chessBoardView"]
            XCTAssertTrue(board.waitForExistence(timeout: 10), "Chess board should appear for \(lang.code)")

            tapSettingsButton(app)
            let historyLink = app.descendants(matching: .any)["playedGamesHistoryLink"]
            XCTAssertTrue(historyLink.waitForExistence(timeout: 5), "Played games history link should exist for \(lang.code)")
            historyLink.tap()

            let firstGame = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "playedGameRow_"))
                .firstMatch
            XCTAssertTrue(firstGame.waitForExistence(timeout: 5), "At least one played game should exist for \(lang.code)")
            firstGame.tap()

            let nextButton = app.buttons["replay_chevron.forward"]
            XCTAssertTrue(nextButton.waitForExistence(timeout: 5), "Replay next button should exist for \(lang.code)")
            nextButton.tap()
            nextButton.tap()

            Thread.sleep(forTimeInterval: 1.0)

            takeScreenshot(app, name: "\(lang.code)_05_Replay")
            app.terminate()
        }
    }
}
