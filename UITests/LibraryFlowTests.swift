import XCTest

/// End-to-end tests on an iPad simulator. Names are unique per run so reruns on the same simulator still pass.
@MainActor
final class LibraryFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private let timeout: TimeInterval = 10
    private static let stressPDFName = "Stress500"

    private func launch(environment: [String: String] = [:]) {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft // keeps the sidebar on screen
        app = XCUIApplication()
        app.launchEnvironment = environment
        app.launch()
    }

    func testNotebookFolderTagAndReaderFlow() throws {
        launch()
        let suffix = String(UUID().uuidString.prefix(6))
        let folder = "Folder \(suffix)"
        let notebook = "Notebook \(suffix)"
        let tag = "tag\(suffix)"

        app.buttons["New Folder"].tap()
        fillAlert(with: folder, confirm: "Create")
        let folderRow = app.staticTexts[folder]
        XCTAssertTrue(folderRow.waitForExistence(timeout: timeout))
        folderRow.tap()

        app.buttons["New"].tap()
        app.buttons["Notebook…"].tap()
        let nameField = app.textFields["Notebook name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: timeout))
        nameField.tap()
        nameField.typeText(notebook)
        app.buttons["Create"].tap()

        let card = documentButton(named: notebook)
        XCTAssertTrue(card.waitForExistence(timeout: timeout), "New notebook should appear in its folder")

        openContextMenu(on: card, expecting: "Tags")
        app.buttons["Tags"].tap()
        app.buttons["New Tag…"].tap()
        fillAlert(with: tag, confirm: "Add")
        XCTAssertTrue(app.staticTexts[tag].waitForExistence(timeout: timeout), "New tag should appear in the sidebar")

        card.tap()
        expect(control("Draw"), "Reader should open the notebook")
        XCTAssertTrue(app.buttons["Close \(notebook)"].exists, "The notebook should open in a tab")
        control("Add Page").tap() // "+" appends a page
        control("Add Page").press(forDuration: 1.5)
        app.buttons["Insert Page After This One"].tap()
        app.buttons["Grid"].tap() // each inserted page can have its own template
        control("Draw").tap()
        control("Draw").tap()

        app.buttons["Library"].tap()
        XCTAssertTrue(app.buttons["Open Tabs"].waitForExistence(timeout: timeout), "Tabs stay open behind the library")
        let saved = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '3 pages'", notebook))
        XCTAssertTrue(saved.firstMatch.waitForExistence(timeout: timeout), "Both added pages should be saved")
        app.buttons["Open Tabs"].tap()
        XCTAssertTrue(app.buttons["Close \(notebook)"].waitForExistence(timeout: timeout))
    }

    /// CI generates a 500-page PDF and passes its path as TEST_RUNNER_STRESS_PDF.
    func testScrollingA500PagePDF() throws {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["STRESS_PDF"], "Set TEST_RUNNER_STRESS_PDF")
        launch(environment: ["NOTEINONE_UITEST_IMPORT": path])
        let card = documentButton(named: Self.stressPDFName)
        XCTAssertTrue(card.waitForExistence(timeout: 30), "The stress PDF should be imported at launch")
        card.tap()
        expect(control("Draw"), "Reader should open the PDF")

        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTMemoryMetric(application: app)], options: options) {
            for _ in 0..<25 {
                app.swipeUp(velocity: .fast)
            }
        }
    }

    /// On a slow simulator a long press on a document sometimes registers as a tap and opens it.
    /// Go back to the library and press again once before failing.
    private func openContextMenu(on element: XCUIElement, expecting item: String) {
        for _ in 1...2 {
            element.press(forDuration: 1.5)
            if app.buttons[item].waitForExistence(timeout: 5) { return }
            let library = app.buttons["Library"]
            if library.exists { library.tap() }
        }
        XCTFail("Context menu with \"\(item)\" did not open")
    }

    private func fillAlert(with text: String, confirm: String) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: timeout))
        alert.textFields.firstMatch.typeText(text)
        alert.buttons[confirm].tap()
    }

    /// Toggles show up as buttons or switches depending on style, so match any element type.
    private func control(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: label).firstMatch
    }

    /// Prints the screen's element tree when the check fails, so CI logs show what was on screen instead.
    private func expect(_ element: XCUIElement, _ message: String) {
        guard !element.waitForExistence(timeout: timeout) else { return }
        print(app.debugDescription)
        XCTFail(message)
    }

    private func documentButton(named title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }
}
