import XCTest

final class KeyboardUITests: XCTestCase {
    func testProductionSurfaceTypingAndScreenshots() {
        let app = XCUIApplication(); app.launchArguments = ["--reset-keyboard-settings"]; app.launch()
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
    func testReferenceSearchLayouts() {
        let app = XCUIApplication(); app.launchArguments = ["--reference-search"]; app.launch()
        app.buttons["openPreview"].tap()
        let canvas = app.otherElements["keyboardCanvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        // Prior tests persist height; restore the reference setting in this
        // dedicated launch, rather than comparing screenshots at random sizes.
        func tap(_ x: Double, _ y: Double) { canvas.coordinate(withNormalizedOffset: CGVector(dx:x,dy:y)).tap() }
        XCTAssertEqual(app.textViews["previewText"].value as? String, "00")
        XCTAssertTrue(app.buttons["translate"].exists)
        XCTAssertTrue(app.buttons["mic"].exists)
        XCTAssertFalse(app.buttons["next"].exists)
        for page in ["alphabet", "symbols", "numeric"] {
            if page == "symbols" { tap(0.07,0.9) }
            if page == "numeric" { tap(0.29,0.9) }
            let attachment = XCTAttachment(image: canvas.screenshot().image)
            attachment.name = "reference-" + page; attachment.lifetime = .keepAlways; add(attachment)
        }
        app.buttons["mic"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "microphone access")).firstMatch.exists)
    }
    func testGlassDarkLayoutAndTyping() { verifyGlass(appearance: "dark") }
    func testGlassLightLayoutAndTyping() { verifyGlass(appearance: "light") }
    private func verifyGlass(appearance: String) {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-keyboard-settings", "--appearance-" + appearance]; app.launch()
        app.buttons["openPreview"].tap()
        let canvas = app.otherElements["keyboardCanvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout:5))
        func frames() -> [String:CGRect] {
            let keys = canvas.descendants(matching:.any).matching(NSPredicate(format:"identifier BEGINSWITH %@","key_")).allElementsBoundByIndex
            return Dictionary(uniqueKeysWithValues:keys.map { ($0.identifier,$0.frame) })
        }
        let before = frames(); XCTAssertEqual(before.count,44)
        app.buttons["settings"].tap()
        app.segmentedControls["themePicker"].buttons["Liquid Glass"].tap()
        app.buttons["panelDone"].tap()
        XCTAssertTrue(canvas.label.contains("Liquid Glass"))
        XCTAssertEqual(before,frames(),"Changing appearance must preserve every touch target")
        let ready = XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","ready"),object:canvas)
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:15),.completed)
        func tap(_ x: Double,_ y: Double) { canvas.coordinate(withNormalizedOffset:CGVector(dx:x,dy:y)).tap() }
        tap(0.45,0.30); tap(0.25,0.30); tap(0.60,0.50); tap(0.55,0.90)
        let corrected = XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","The "),object:app.textViews["previewText"])
        XCTAssertEqual(XCTWaiter.wait(for:[corrected],timeout:5),.completed)
        for page in ["alphabet","symbols","numeric"] {
            if page == "symbols" { tap(0.07,0.90) }
            if page == "numeric" { tap(0.29,0.90) }
            let capture = XCTAttachment(image:app.otherElements["keyboardSurface"].screenshot().image)
            capture.name = "glass-" + appearance + "-" + page; capture.lifetime = .keepAlways; add(capture)
        }
        tap(0.26,0.125); tap(0.50,0.375); tap(0.74,0.625); tap(0.50,0.90)
        XCTAssertEqual(app.textViews["previewText"].value as? String,"The 1590")
        app.terminate(); app.launchArguments = ["--appearance-"+appearance]; app.launch()
        app.buttons["openPreview"].tap()
        XCTAssertTrue(app.otherElements["keyboardCanvas"].label.contains("Liquid Glass"),"Theme must survive relaunch")
    }
    func testClipboardImportPinAndPersistence() {
        let app = XCUIApplication(); app.launchArguments = ["--reset-keyboard-settings","--clipboard-fixture"]; app.launch()
        app.buttons["openPreview"].tap(); app.buttons["clipboard"].tap(); app.buttons["importClipboard"].tap()
        let pin = app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","pin_")).firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout:5)); pin.tap()
        app.buttons["clearClipboard"].tap()
        let clip = app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","clip_")).firstMatch
        XCTAssertTrue(clip.exists); clip.tap()
        XCTAssertEqual(app.textViews["previewText"].value as? String,"Clipboard verification")
        app.terminate(); app.launchArguments = []; app.launch(); app.buttons["openPreview"].tap(); app.buttons["clipboard"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","clip_")).firstMatch.exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format:"identifier BEGINSWITH %@","pin_")).firstMatch.label,"Unpin")
    }
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
