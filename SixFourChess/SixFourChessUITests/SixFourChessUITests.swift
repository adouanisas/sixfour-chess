//
//  SixFourChessAppUITests.swift
//  SixFourChessAppUITests
//
//  Created by Ahmed Adouani on 02/11/2025.
//

import XCTest

final class SixFourChessAppUITests: XCTestCase {

    @MainActor
    func testNewGameConfirmation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["--uitesting", "--screenshot-scenario", "board", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()

        let reset = app.buttons["newGameButton"]
        XCTAssertTrue(reset.waitForExistence(timeout: 8))
        reset.tap()
        let cancel = app.alerts.buttons["Annuler"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 4))
        cancel.tap()
        XCTAssertTrue(app.buttons["historyButton"].isEnabled)
        reset.tap()
        let confirm = app.alerts.buttons["Nouvelle partie"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        confirm.tap()
        XCTAssertFalse(app.buttons["historyButton"].isEnabled)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let app = XCUIApplication()
            app.launchArguments += ["--isolated-storage"]
            app.launch()
        }
    }
}
