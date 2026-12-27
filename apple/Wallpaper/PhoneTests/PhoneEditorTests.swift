import XCTest

final class PhoneEditorTests: XCTestCase {
    @MainActor func testATextureIsChosenAndThePictureIsSaved() {
        let app = XCUIApplication()
        app.launch()
        shoot(app, "1 start")
        app.buttons["Photo or Texture"].tap()
        XCTAssert(app.buttons["Choose File…"].exists && app.buttons["Choose Photo…"].exists)
        app.buttons["Add Texture"].tap()
        XCTAssert(app.sliders["Depth"].waitForExistence(timeout: 3))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Texture: '")).firstMatch.tap()
        app.buttons["Seeded"].tap()
        let field = app.descendants(matching: .any)["Brightness"].firstMatch
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)).press(forDuration: 0.1, thenDragTo: field.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4)))
        app.descendants(matching: .any)["Hue"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        app.buttons["type"].tap()
        app.buttons["Auto"].firstMatch.tap()
        sleep(3)
        shoot(app, "2 texture")

        app.buttons["Hide controls"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssert(app.buttons["Set Wallpaper"].waitForNonExistence(timeout: 3))
        shoot(app, "3 alone")
        app.buttons["Show controls"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()

        sleep(1) // The sheet is sliding in.
        app.buttons["Save to Photos"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved to Photos'")).firstMatch.waitForExistence(timeout: 20))
        shoot(app, "4 saved")

    }

    /// Set runs the shortcut, and offers it when it isn't there. Needs a simulator without it.
    @MainActor func testSetOffersAMissingShortcut() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Set Wallpaper"].tap()
        XCTAssert(app.alerts.buttons["Add Shortcut"].waitForExistence(timeout: 20))
        sleep(1)
        shoot(app, "1 missing")
        app.alerts.buttons["Add Shortcut"].tap()
        XCTAssert(XCUIApplication(bundleIdentifier: "com.apple.shortcuts").wait(for: .runningForeground, timeout: 15))
    }

    /// Random Colors makes a gradient of chosen colors, and keeps the texture there is.
    @MainActor func testRandomColorsKeepTheTexture() {
        let app = XCUIApplication()
        app.launch()
        if !app.sliders["Depth"].exists {
            app.buttons["Photo or Texture"].tap()
            app.buttons["Add Texture"].tap()
        }
        app.buttons["type"].tap()
        app.buttons["Solid"].firstMatch.tap()
        for n in 1...3 {
            app.buttons["Random Colors"].tap()
            XCTAssertEqual(app.buttons["type"].value as? String, "Custom")
            XCTAssert(app.sliders["Depth"].exists)
            sleep(1)
            shoot(app, "\(n) random")
        }
    }

    /// A photo from the library starts as Duotone at its full strength.
    @MainActor func testAPhotoStartsAsDuotone() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Photo or Texture"].tap()
        app.buttons["Choose Photo…"].tap()
        sleep(4)
        shoot(app, "1 library")
        app.images.matching(NSPredicate(format: "label CONTAINS 'Photo' OR label CONTAINS 'photo'")).firstMatch.tap()
        XCTAssert(app.buttons["Blend: Duotone"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.sliders["Strength"].normalizedSliderPosition, 1, accuracy: 0.01)
        sleep(2)
        shoot(app, "2 duotone")
        app.buttons["Photo or Texture"].tap()
        app.buttons["Choose File…"].tap()
        sleep(4)
        shoot(app, "3 files")
    }

    /// On its side, the whole sheet is still on the display.
    @MainActor func testTheSheetFitsOnItsSide() {
        let app = XCUIApplication()
        app.launch()
        if !app.sliders["Size"].exists {
            app.buttons["Photo or Texture"].tap()
            app.buttons["Add Texture"].tap()
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(3)
        shoot(app, "1 side")
        let window = app.windows.firstMatch.frame
        for part in [app.buttons["Set Wallpaper"], app.buttons["type"], app.sliders["Size"]] { XCTAssert(window.contains(part.frame), part.debugDescription) }
    }

    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
