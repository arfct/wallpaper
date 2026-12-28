import XCTest

final class PhoneEditorTests: XCTestCase {
    @MainActor func testATextureIsChosenAndThePictureIsSaved() {
        let app = XCUIApplication()
        app.launch()
        clear(app)
        shoot(app, "1 start")
        app.buttons["Add Texture"].tap()
        XCTAssert(app.sliders["Texture depth"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Add Texture"].exists)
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
        app.buttons["More"].tap()
        app.buttons["Save to Photos"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved to Photos'")).firstMatch.waitForExistence(timeout: 20))
        shoot(app, "4 saved")

        app.buttons["More"].tap()
        app.buttons["Set Up Shortcut"].tap()
        XCTAssert(app.links["Add Shortcut"].waitForExistence(timeout: 3))
        shoot(app, "5 setup")
    }

    /// Random Colors makes a gradient of chosen colors, and keeps the texture there is.
    @MainActor func testRandomColorsKeepTheTexture() {
        let app = XCUIApplication()
        app.launch()
        if app.buttons["Add Texture"].exists { app.buttons["Add Texture"].tap() }
        app.buttons["type"].tap()
        app.buttons["Solid"].firstMatch.tap()
        for n in 1...3 {
            app.buttons["Random Colors"].tap()
            XCTAssertEqual(app.buttons["type"].value as? String, "Custom")
            XCTAssert(app.sliders["Texture depth"].exists)
            sleep(1)
            shoot(app, "\(n) random")
        }
    }

    /// Each effect is added from the bottom row and taken off from its own, and Highlight needs a slope.
    @MainActor func testEffectsAreAddedAndTakenOff() {
        let app = XCUIApplication()
        app.launch()
        clear(app)
        XCTAssertFalse(app.buttons["Highlight needs a texture or a curve"].isEnabled)
        app.buttons["Add Curve"].tap()
        XCTAssert(app.buttons["Curve: Vertical"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.sliders["Curve amount"].value as? String, "50% convex")
        app.buttons["Add Highlight"].tap()
        XCTAssertEqual(app.sliders["Highlight strength"].value as? String, "50%")
        app.buttons["Remove Highlight"].tap()
        app.buttons["Add Texture"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Texture: '")).firstMatch.tap()
        app.buttons["Reeded"].tap()
        app.buttons["Add Highlight"].tap()
        XCTAssertEqual(app.sliders["Highlight strength"].value as? String, "80%")
        app.buttons["Remove Texture"].tap()
        app.buttons["Remove Curve"].tap()
        XCTAssert(app.sliders["Highlight strength"].exists)
        app.buttons["Remove Highlight"].tap()
        XCTAssert(app.buttons["Add Texture"].exists && app.buttons["Add Curve"].exists)
        XCTAssertFalse(app.buttons["Highlight needs a texture or a curve"].isEnabled)
    }

    /// Turning Auto over makes it Custom, and Solid has nothing to turn over.
    @MainActor func testSwapTurnsTheColorsOver() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["type"].tap()
        app.buttons["Solid"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Swap Colors"].isEnabled)
        app.buttons["type"].tap()
        app.buttons["Auto"].firstMatch.tap()
        app.buttons["Swap Colors"].tap()
        XCTAssertEqual(app.buttons["type"].value as? String, "Custom")
        XCTAssert(app.buttons["Top color"].exists && app.buttons["Bottom color"].exists)
        shoot(app, "1 swapped")
    }

    /// A photo from the library starts as Duotone at its full strength.
    @MainActor func testAPhotoStartsAsDuotone() {
        let app = XCUIApplication()
        app.launch()
        clear(app)
        choosePhoto(app)
        XCTAssertEqual(app.sliders["Photo strength"].normalizedSliderPosition, 1, accuracy: 0.01)
        sleep(2)
        shoot(app, "2 duotone")
        app.buttons["Choose Another Photo"].tap()
        app.buttons["Choose File…"].tap()
        sleep(4)
        shoot(app, "3 files")
    }

    /// A photo goes behind the texture there is, each is taken off by itself, and all four effects fit.
    @MainActor func testAPhotoAndATextureAreTogether() {
        let app = XCUIApplication()
        app.launch()
        clear(app)
        app.buttons["Add Texture"].tap()
        choosePhoto(app)
        XCTAssert(app.sliders["Texture depth"].exists)
        app.buttons["Add Curve"].tap()
        app.buttons["Add Highlight"].tap()
        sleep(3)
        shoot(app, "2 all")
        let window = app.windows.firstMatch.frame
        for part in [app.buttons["Set Wallpaper"], app.buttons["Random Colors"], app.sliders["Highlight strength"]] { XCTAssert(window.contains(part.frame) && part.isHittable, part.debugDescription) }
        app.buttons["Remove Texture"].tap()
        XCTAssert(app.sliders["Photo strength"].exists)
        app.buttons["Add Texture"].tap()
        XCTAssert(app.sliders["Photo strength"].exists)
        app.buttons["Remove Photo"].tap()
        XCTAssert(app.sliders["Texture depth"].exists)
        XCTAssert(app.buttons["Add Photo"].exists)
    }

    /// On its side, the whole sheet is still on the display, and the rows that don't fit scroll.
    @MainActor func testTheSheetFitsOnItsSide() {
        let app = XCUIApplication()
        app.launch()
        for add in ["Add Texture", "Add Curve", "Add Highlight"] where app.buttons[add].exists { app.buttons[add].tap() }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(3)
        shoot(app, "1 side")
        let window = app.windows.firstMatch.frame
        for part in [app.buttons["Set Wallpaper"], app.buttons["type"], app.buttons["Swap Colors"], app.buttons["Random Colors"], app.sliders["Curve amount"]] { XCTAssert(window.contains(part.frame) && part.isHittable, part.debugDescription) }
        app.buttons["Curve: Vertical"].firstMatch.swipeUp()
        sleep(1)
        shoot(app, "2 scrolled")
        XCTAssert(app.sliders["Highlight strength"].isHittable)
    }

    /// The controls are as far from the display's left as from its right, also where a fold has its status bar at one side.
    @MainActor func testTheControlsFillTheSheet() {
        let app = XCUIApplication()
        app.launch()
        clear(app)
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(app.buttons["Add Photo"].frame.minX - window.minX, window.maxX - app.buttons["Random Colors"].frame.maxX, accuracy: 4)
    }

    /// Takes off what an earlier test left.
    @MainActor private func clear(_ app: XCUIApplication) {
        for effect in ["Curve", "Photo", "Texture", "Highlight"] where app.buttons["Remove \(effect)"].exists { app.buttons["Remove \(effect)"].tap() }
    }

    /// Adds the library's first photo.
    @MainActor private func choosePhoto(_ app: XCUIApplication) {
        app.buttons["Add Photo"].tap()
        XCTAssert(app.buttons["Choose File…"].exists)
        app.buttons["Choose Photo…"].tap()
        sleep(4)
        shoot(app, "1 library")
        app.images.matching(NSPredicate(format: "label CONTAINS 'Photo' OR label CONTAINS 'photo'")).firstMatch.tap()
        XCTAssert(app.buttons["Blend: Duotone"].waitForExistence(timeout: 10))
    }

    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
