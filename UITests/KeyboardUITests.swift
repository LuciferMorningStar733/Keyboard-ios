import XCTest

final class KeyboardUITests: XCTestCase {
    func testProductionSurfaceTypingAndScreenshots() {
        let app = XCUIApplication(); app.launch()
        app.buttons["openPreview"].tap()
        let canvas = app.otherElements["keyboardCanvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        // Model must have populated suggestion bar before correction checks.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "ready"), object: canvas)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
        func tap(_ x: Double, _ y: Double) { canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }
        // Fresh sentence => capitalised T. Type a real typo and a boundary.
        tap(0.45, 0.30); tap(0.25, 0.30); tap(0.60, 0.50); tap(0.55, 0.90)
        let corrected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "The "), object: app.textViews["previewText"])
        XCTAssertEqual(XCTWaiter.wait(for: [corrected], timeout: 5), .completed)
        screenshot("alphabet")
        tap(0.07, 0.90); screenshot("symbols")
        tap(0.29, 0.875); screenshot("numeric")
        tap(0.26, 0.125); tap(0.50, 0.375); tap(0.74, 0.625); tap(0.50, 0.875)
        XCTAssertEqual(app.textViews["previewText"].value as? String, "The 1590")
        let originalHeight = canvas.frame.height
        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["importGeminiKey"].exists)
        XCTAssertTrue(app.buttons["importGeminiModel"].exists)
        app.sliders["Keyboard height"].adjust(toNormalizedSliderPosition: 0.8)
        app.buttons["panelDone"].tap()
        XCTAssertGreaterThan(canvas.frame.height, originalHeight + 50)

    }
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
