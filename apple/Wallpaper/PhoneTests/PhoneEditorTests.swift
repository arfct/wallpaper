import XCTest

final class PhoneEditorTests: XCTestCase {
    @MainActor func testATextureIsChosenAndThePictureIsSaved() {
        let app = start()
        shoot("1 start")
        app.buttons["Texture"].tap()
        XCTAssert(app.sliders["Texture depth"].waitForExistence(timeout: 3))
        XCTAssert(app.sliders["Texture size"].exists)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Texture: '")).firstMatch.tap()
        app.buttons["Seeded"].tap()
        sleep(2)
        shoot("2 texture")
        app.buttons["Color"].firstMatch.tap()
        let field = app.descendants(matching: .any)["Brightness"].firstMatch
        XCTAssert(field.waitForExistence(timeout: 3))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)).press(forDuration: 0.1, thenDragTo: field.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4)))
        XCTAssertNotEqual(field.value as? String, "")
        app.descendants(matching: .any)["Hue"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()

        app.buttons["Save to Photos"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved to Photos'")).firstMatch.waitForExistence(timeout: 20))
        shoot("3 saved")
    }

    /// Set runs the shortcut, and offers it when it isn't there. Needs a simulator without it.
    @MainActor func testSetOffersAMissingShortcut() {
        let app = start()
        app.buttons["Set Wallpaper"].tap()
        XCTAssert(app.alerts.buttons["Add Shortcut"].waitForExistence(timeout: 20))
        sleep(1)
        shoot("1 missing")
        app.alerts.buttons["Add Shortcut"].tap()
        XCTAssert(XCUIApplication(bundleIdentifier: "com.apple.shortcuts").wait(for: .runningForeground, timeout: 15))
    }

    /// A link's wallpaper takes the place of the one there is only when that is chosen.
    @MainActor func testALinkAsksBeforeReplacing() {
        start().terminate()
        let app = XCUIApplication()
        app.launchEnvironment["_XCAppClipURL"] = "https://wallpaper.fyi/edit#gradient_0.80000_0.15500_62.000_texture_linen_0.600_1.000"
        app.launch()
        XCTAssert(app.alerts.buttons["Cancel"].waitForExistence(timeout: 10))
        sleep(1)
        shoot("1 link")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertEqual(app.buttons["Texture"].value as? String, "Off")
        app.terminate()
        app.launch()
        app.alerts.buttons["Replace"].tap()
        XCTAssert(app.buttons["Texture"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Texture"].value as? String, "On")
    }

    /// About has the version and the links, and Privacy Policy opens in the browser.
    @MainActor func testAboutLinksToThePrivacyPolicy() {
        let app = start()
        app.buttons["More"].tap()
        XCTAssert(app.buttons["About"].waitForExistence(timeout: 3))
        sleep(1)
        shoot("1 menu")
        app.buttons["About"].tap()
        let policy = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Privacy Policy'")).firstMatch
        XCTAssert(policy.waitForExistence(timeout: 3))
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label MATCHES 'Version [0-9.]+ · Build [0-9]+'")).firstMatch.exists)
        sleep(1)
        shoot("2 about")
        policy.tap()
        XCTAssert(XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(for: .runningForeground, timeout: 15))
        sleep(8)
        shoot("3 policy")
    }

    /// About's website row shares it, and has Open in Safari; the button at the top shares the App Store page.
    @MainActor func testAboutShares() {
        let app = start()
        app.buttons["More"].tap()
        app.buttons["About"].tap()
        let store = app.buttons["Share Artifact Wallpaper"]
        XCTAssert(store.waitForExistence(timeout: 3))
        sleep(1)
        shoot("1 about")
        store.tap()
        sleep(3)
        shoot("2 store")
        app.terminate()
        app.launch()
        app.buttons["More"].tap()
        app.buttons["About"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Website'")).firstMatch.tap()
        let browser = app.descendants(matching: .any)["Open in Safari"].firstMatch
        XCTAssert(browser.waitForExistence(timeout: 10))
        sleep(2)
        shoot("3 website")
        if !browser.isHittable { app.swipeUp() }
        browser.tap()
        XCTAssert(XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(for: .runningForeground, timeout: 15))
    }

    /// Random Colors makes a gradient of chosen colors, and keeps the texture there is.
    @MainActor func testRandomColorsKeepTheTexture() {
        let app = start()
        app.buttons["Texture"].tap()
        app.buttons["Color"].firstMatch.tap()
        choose("Solid", app)
        app.buttons["Random Colors"].tap()
        XCTAssert(app.buttons["Gradient: Custom"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["Texture"].value as? String, "On")
        sleep(2)
        shoot("1 random")
    }

    /// Choosing an effect adds it, its switch turns it off and on as it was, and Lighting needs a slope.
    @MainActor func testEffectsAreAddedAndTakenOff() {
        let app = start()
        XCTAssertFalse(app.buttons["Lighting"].isEnabled)
        app.buttons["Bend"].tap()
        XCTAssert(app.buttons["Curve: Vertical"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.sliders["Curve amount"].value as? String, "50% convex")
        app.buttons["Lighting"].tap()
        XCTAssert(app.sliders["Highlight strength"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.sliders["Highlight strength"].value as? String, "50%")
        sleep(2)
        shoot("1 lighting")
        // It ends where the buttons beside the preview do, clear of the amount.
        XCTAssertEqual(app.switches["Lighting"].firstMatch.frame.maxX, app.buttons["More"].frame.maxX, accuracy: 3)
        app.sliders["Highlight strength"].adjust(toNormalizedSliderPosition: 0.8)
        let strength = app.sliders["Highlight strength"].value as? String
        flip("Lighting", app)
        XCTAssertEqual(app.buttons["Lighting"].value as? String, "Off")
        XCTAssertFalse(app.sliders["Highlight strength"].isEnabled)
        sleep(1)
        shoot("2 off")
        flip("Lighting", app)
        XCTAssertEqual(app.buttons["Lighting"].value as? String, "On")
        XCTAssertEqual(app.sliders["Highlight strength"].value as? String, strength)
        flip("Lighting", app)
        app.buttons["Bend"].tap()
        flip("Bend", app)
        XCTAssertEqual(app.buttons["Bend"].value as? String, "Off")
        XCTAssertFalse(app.buttons["Lighting"].isEnabled)
    }

    /// Turning Auto over makes it Custom, with a middle color to move, and Solid can't be turned.
    @MainActor func testTheColorRow() {
        let app = start()
        choose("Solid", app)
        XCTAssertFalse(app.buttons["Swap Colors"].isEnabled)
        choose("Auto", app)
        app.buttons["Swap Colors"].tap()
        XCTAssert(app.buttons["Gradient: Custom"].waitForExistence(timeout: 3))
        XCTAssert(app.buttons["Top color"].exists && app.buttons["Bottom color"].exists)
        XCTAssertFalse(app.sliders["Photo strength"].exists)
        let middle = app.descendants(matching: .any)["Middle color"].firstMatch
        XCTAssert(middle.waitForExistence(timeout: 3))
        moveMiddle(app, by: 60)
        XCTAssertGreaterThan(across(middle.value as! String), 50)
        sleep(1)
        shoot("1 middle")
    }

    /// A photo from the library starts as Recolor at its full strength, and goes behind the texture there is.
    @MainActor func testAPhotoStartsAsRecolor() {
        let app = start()
        app.buttons["Texture"].tap()
        app.buttons["Image"].tap()
        XCTAssert(app.buttons["Choose File…"].waitForExistence(timeout: 3))
        app.buttons["Choose Photo…"].tap()
        sleep(4)
        app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '")).firstMatch.tap()
        XCTAssert(app.switches["Image"].waitForExistence(timeout: 10))
        XCTAssert(app.buttons["Choose Photo…"].isHittable && app.buttons["Choose File…"].isHittable)
        XCTAssertFalse(app.sliders["Photo strength"].exists)
        XCTAssertEqual(app.buttons["Texture"].value as? String, "On")
        sleep(2)
        shoot("1 image")
        app.buttons["Color"].firstMatch.tap()
        XCTAssert(app.buttons["Blend: Recolor"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.sliders["Photo strength"].normalizedSliderPosition, 1, accuracy: 0.01)
        sleep(1)
        shoot("1 color")
        app.buttons["Image"].tap()
        let photo = app.descendants(matching: .any)["Photo position"].firstMatch
        XCTAssertEqual(photo.value as? String, "50% across, 50% down, 100% size")
        photo.pinch(withScale: 2, velocity: 2)
        let zoomed = photo.value as! String
        XCTAssertFalse(zoomed.hasSuffix(" 100% size"), zoomed)
        drag(photo, from: (0.3, 0.3), to: (0.7, 0.6))
        let moved = photo.value as! String
        XCTAssertLessThan(across(moved), across(zoomed))
        XCTAssertEqual(moved.components(separatedBy: ", ").last, zoomed.components(separatedBy: ", ").last)
        sleep(2)
        shoot("2 moved")
        app.terminate()
        app.launch()
        app.buttons["Image"].tap()
        XCTAssertEqual(app.descendants(matching: .any)["Photo position"].firstMatch.value as? String, moved)
        flip("Image", app)
        XCTAssertEqual(app.buttons["Image"].value as? String, "Off")
        XCTAssertEqual(app.buttons["Texture"].value as? String, "On")
        flip("Image", app)
        XCTAssertEqual(app.descendants(matching: .any)["Photo position"].firstMatch.value as? String, moved)
    }

    /// Two fingers turn the photo, which stays turned, and Reset takes it off.
    @MainActor func testAPhotoIsTurnedAndReset() {
        let app = start()
        app.buttons["Image"].tap()
        app.buttons["Choose Photo…"].tap()
        sleep(4)
        app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '")).firstMatch.tap()
        XCTAssert(app.switches["Image"].waitForExistence(timeout: 10))
        let photo = app.descendants(matching: .any)["Photo position"].firstMatch
        sleep(2)
        shoot("1 upright")
        photo.rotate(.pi / 6, withVelocity: 1)
        sleep(1)
        let turned = photo.value as! String
        XCTAssert(turned.contains("turned "), turned)
        XCTAssertFalse(turned.contains("-"), turned)
        shoot("2 turned")
        app.terminate()
        app.launch()
        app.buttons["Image"].tap()
        XCTAssertEqual(photo.value as? String, turned)
        reset(app)
        XCTAssertEqual(app.buttons["Image"].value as? String, "")
        sleep(1)
        shoot("3 reset")
    }

    /// The setting asks for Photos when it is turned on, and is kept.
    @MainActor func testSavingWhenSetIsKept() {
        let app = start()
        let setting = app.descendants(matching: .any)["Save to Photos When Set"].firstMatch
        app.buttons["More"].tap()
        XCTAssert(setting.waitForExistence(timeout: 3))
        sleep(1)
        shoot("1 off")
        setting.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        app.terminate()
        app.launch()
        app.buttons["More"].tap()
        XCTAssert(setting.waitForExistence(timeout: 3))
        sleep(1)
        shoot("2 on")
        XCTAssert(setting.isSelected || setting.value as? String == "1", setting.debugDescription)
        setting.tap()
    }

    /// Blur is on the image's row, and works only with a texture, whose blur it changes.
    @MainActor func testBlurChangesTheTexturesOwn() {
        let app = start()
        app.buttons["Image"].tap()
        app.buttons["Choose Photo…"].tap()
        sleep(4)
        app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '")).firstMatch.tap()
        XCTAssert(app.switches["Image"].waitForExistence(timeout: 10))
        let blur = app.sliders["Image blur"]
        XCTAssert(blur.waitForExistence(timeout: 3))
        XCTAssertFalse(blur.isEnabled)
        sleep(1)
        shoot("0 no texture")
        app.buttons["Texture"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Texture: '")).firstMatch.tap()
        app.buttons["Plaster"].tap()
        app.sliders["Texture depth"].adjust(toNormalizedSliderPosition: 1)
        app.buttons["Image"].tap()
        XCTAssert(blur.isEnabled)
        XCTAssertEqual(blur.value as? String, "100%")
        for (name, position) in [("1 none", 0.0), ("2 middle", 0.5), ("3 most", 1.0)] {
            blur.adjust(toNormalizedSliderPosition: position)
            sleep(2)
            shoot(name)
        }
        XCTAssertEqual(blur.value as? String, "200%")
        app.terminate()
        app.launch()
        app.buttons["Image"].tap()
        XCTAssertEqual(app.sliders["Image blur"].value as? String, "200%")
    }

    /// A photo starts with the lighter color on top. Swapping the colors in Recolor turns its light and dark over, and a second swap puts them back.
    @MainActor func testSwapTurnsRecolorOver() {
        let app = start()
        choose("Auto", app)
        app.buttons["Swap Colors"].tap()
        sleep(2)
        shoot("0 dark on top")
        app.buttons["Image"].tap()
        app.buttons["Choose Photo…"].tap()
        sleep(4)
        app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '")).firstMatch.tap()
        XCTAssert(app.switches["Image"].waitForExistence(timeout: 10))
        app.buttons["Color"].firstMatch.tap()
        XCTAssert(app.buttons["Blend: Recolor"].waitForExistence(timeout: 3))
        XCTAssert(app.buttons["Gradient: Custom"].exists)
        for name in ["1 before", "2 swapped", "3 back"] {
            sleep(2)
            shoot(name)
            app.buttons["Swap Colors"].tap()
        }
    }

    /// A drag from the middle and a pinch make the texture larger, and a drag toward it smaller.
    @MainActor func testTheTextureIsSizedOnThePreview() {
        let app = start()
        app.buttons["Texture"].tap()
        let slider = app.sliders["Texture size"]
        XCTAssert(slider.waitForExistence(timeout: 3))
        sleep(1)
        let preview = app.descendants(matching: .any)["Preview"].firstMatch
        slider.adjust(toNormalizedSliderPosition: 0.3)
        let first = percent(slider)
        drag(preview, from: (0.5, 0.75), to: (0.5, 0.9))
        let larger = percent(slider)
        XCTAssertGreaterThan(larger, first)
        shoot("1 larger")
        drag(preview, from: (0.5, 0.9), to: (0.5, 0.6))
        let smaller = percent(slider)
        XCTAssertLessThan(smaller, larger)
        preview.pinch(withScale: 1.5, velocity: 1)
        XCTAssertGreaterThan(percent(slider), smaller)
    }

    /// A thumb let go near a stop is on it, one brought slowly through a stop gets past it, and one between stops stays there.
    @MainActor func testASliderStops() {
        let app = start()
        app.buttons["Texture"].tap()
        let slider = app.sliders["Texture depth"]
        XCTAssert(slider.waitForExistence(timeout: 3))
        for stop in [50, 75, 0, 100, 25] {
            slide(slider, to: Double(stop) / 100)
            XCTAssertEqual(percent(slider), stop)
        }
        shoot("1 stopped")
        slide(slider, to: 0.63)
        XCTAssertGreaterThan(percent(slider), 53)
        app.buttons["Bend"].tap()
        let bend = app.sliders["Curve amount"]
        XCTAssert(bend.waitForExistence(timeout: 3))
        slide(bend, to: 0.5)
        XCTAssertEqual(bend.value as? String, "0% convex")
        slide(bend, to: 0.25)
        XCTAssertEqual(bend.value as? String, "50% concave")
        shoot("2 concave")
    }

    /// A drag up or down bends the sheet that way, one sideways bends it across, and a ball stays one.
    @MainActor func testTheSheetIsBentOnThePreview() {
        let app = start()
        app.buttons["Bend"].tap()
        let slider = app.sliders["Curve amount"]
        XCTAssert(slider.waitForExistence(timeout: 3))
        sleep(1)
        let preview = app.descendants(matching: .any)["Preview"].firstMatch
        drag(preview, from: (0.5, 0.3), to: (0.5, 0.7))
        XCTAssert(app.buttons["Curve: Vertical"].exists)
        XCTAssert((slider.value as! String).hasSuffix("concave"), slider.value as! String)
        drag(preview, from: (0.3, 0.5), to: (0.7, 0.5))
        XCTAssert(app.buttons["Curve: Horizontal"].waitForExistence(timeout: 3))
        XCTAssert((slider.value as! String).hasSuffix("convex"), slider.value as! String)
        sleep(1)
        shoot("1 across")
        app.buttons["Curve: Horizontal"].tap()
        app.buttons["Spherical"].tap()
        drag(preview, from: (0.5, 0.3), to: (0.5, 0.5))
        XCTAssert(app.buttons["Curve: Spherical"].exists)
    }

    /// The light goes where the finger is and is kept, also when it is turned off and on.
    @MainActor func testTheLightIsMovedOnThePreview() {
        let app = start()
        app.buttons["Texture"].tap()
        app.buttons["Lighting"].tap()
        let light = app.descendants(matching: .any)["Light"].firstMatch
        XCTAssert(light.waitForExistence(timeout: 3))
        sleep(1)
        let first = light.value as! String
        // A Duo's outer screen shows the middle of a wallpaper drawn for the inner one.
        let shown = app.buttons["Show Inner Screen"].exists ? (466.0 / 678) / (951.0 / 669) : 1
        for (i, at) in [(0.75, 0.25), (0.3, 0.7)].enumerated() {
            drag(light, from: (0.5, 0.5), to: at)
            XCTAssertEqual(Double(across(light.value as! String)), (0.5 + (at.0 - 0.5) * shown) * 100, accuracy: 3)
            sleep(2)
            shoot("\(i + 1) moved")
        }
        let moved = light.value as! String
        app.terminate()
        app.launch()
        app.buttons["Lighting"].tap()
        XCTAssertEqual(app.descendants(matching: .any)["Light"].firstMatch.value as? String, moved)
        XCTAssertNotEqual(moved, first)
        flip("Lighting", app)
        flip("Lighting", app)
        XCTAssertEqual(app.descendants(matching: .any)["Light"].firstMatch.value as? String, moved)
    }

    /// A tap beside the dots puts the picker away and brings it back, and one on a dot brings it.
    @MainActor func testTheColorPickerIsPutAway() {
        let app = start()
        choose("Auto", app)
        app.buttons["Swap Colors"].tap()
        let field = app.descendants(matching: .any)["Brightness"].firstMatch
        XCTAssert(field.waitForExistence(timeout: 3))
        let beside = CGVector(dx: 0.9, dy: 0.03)
        app.buttons["Hide color picker"].coordinate(withNormalizedOffset: beside).tap()
        XCTAssert(field.waitForNonExistence(timeout: 3))
        sleep(1)
        shoot("1 hidden")
        app.buttons["Show color picker"].coordinate(withNormalizedOffset: beside).tap()
        XCTAssert(field.waitForExistence(timeout: 3))
        app.buttons["Hide color picker"].coordinate(withNormalizedOffset: beside).tap()
        XCTAssert(field.waitForNonExistence(timeout: 3))
        app.buttons["Bottom color"].tap()
        XCTAssert(field.waitForExistence(timeout: 3))
        XCTAssert(app.buttons["Bottom color"].isSelected)
    }

    /// A Duo's button previews its other screen, and full screen goes back to the one the app is on. A device with one screen has no button.
    @MainActor func testTheOtherScreenIsPreviewed() {
        let app = start()
        app.buttons["Texture"].tap()
        let preview = app.descendants(matching: .any)["Preview"].firstMatch
        XCTAssert(preview.waitForExistence(timeout: 3))
        sleep(1)
        let inner = app.buttons["Show Inner Screen"]
        guard ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" else { return XCTAssertFalse(inner.exists) }
        shoot("1 outer")
        XCTAssertEqual(preview.frame.width / preview.frame.height, 466.0 / 678, accuracy: 0.01)
        inner.tap()
        let outer = app.buttons["Show Outer Screen"]
        XCTAssert(outer.waitForExistence(timeout: 3))
        sleep(2)
        // On its side.
        XCTAssertEqual(preview.frame.width / preview.frame.height, 951.0 / 669, accuracy: 0.01)
        XCTAssertFalse(preview.frame.intersects(outer.frame))
        shoot("2 inner")
        app.buttons["Color"].firstMatch.tap()
        let hue = app.descendants(matching: .any)["Hue"].firstMatch
        XCTAssert(hue.waitForExistence(timeout: 3) && hue.isHittable)
        sleep(1)
        shoot("2 inner color")
        app.buttons["Texture"].tap()
        app.buttons["Full screen preview"].tap()
        XCTAssert(inner.waitForExistence(timeout: 3))
        sleep(2)
        XCTAssertEqual(preview.frame.width / preview.frame.height, 466.0 / 678, accuracy: 0.01)
        shoot("3 full")
        inner.tap()
        XCTAssert(app.buttons["Full screen preview"].waitForExistence(timeout: 3))
        outer.tap()
    }

    /// Every part is on the display and apart from the others, upright and on its side, with one slider and with two.
    @MainActor func testThePartsFit() { partsFit(start()) }

    /// The same with the preview filling the display, which a drag still reaches.
    @MainActor func testThePartsFitOnAFullPreview() {
        let app = start()
        app.buttons["Full screen preview"].tap()
        app.buttons["Texture"].tap()
        sleep(1)
        let preview = app.descendants(matching: .any)["Preview"].firstMatch
        let (whole, window) = (preview.frame, app.windows.firstMatch.frame)
        XCTAssert(whole.insetBy(dx: -1, dy: -1).contains(window), "\(whole) \(window)")
        // The last size is kept, and may be the largest.
        app.sliders["Texture size"].adjust(toNormalizedSliderPosition: 0.3)
        let first = percent(app.sliders["Texture size"])
        drag(preview, from: (0.5, 0.4), to: (0.5, 0.2))
        XCTAssertGreaterThan(percent(app.sliders["Texture size"]), first)
        app.buttons["Color"].firstMatch.tap()
        choose("Auto", app)
        app.buttons["Swap Colors"].tap()
        for dot in ["Top color", "Bottom color"] {
            app.buttons[dot].tap()
            XCTAssert(app.buttons[dot].isSelected)
            sleep(1)
            shoot(dot)
        }
        defer { XCUIDevice.shared.orientation = .portrait }
        for way in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = way
            sleep(3)
            moveMiddle(app, by: 1000)
            let middle = app.descendants(matching: .any)["Middle color"].firstMatch
            XCTAssert(middle.waitForExistence(timeout: 3) && middle.isHittable)
            XCTAssertGreaterThan(app.buttons["Bottom color"].frame.midY - middle.frame.midY, 24)
            shoot("middle low \(way.rawValue)")
        }
        partsFit(app)
        // It is still turning upright.
        sleep(3)
        app.buttons["Inset preview"].tap()
        XCTAssert(app.buttons["Full screen preview"].waitForExistence(timeout: 3))
    }

    @MainActor private func partsFit(_ app: XCUIApplication) {
        defer { XCUIDevice.shared.orientation = .portrait }
        for (name, way) in [("upright", UIDeviceOrientation.portrait), ("side", .landscapeLeft)] {
            XCUIDevice.shared.orientation = way
            sleep(3)
            let window = app.windows.firstMatch.frame
            for effect in ["Color", "Texture"] {
                app.buttons[effect].firstMatch.tap()
                sleep(2)
                shoot("\(name) \(effect)")
                let parts = ["Set Wallpaper", "More", "Full screen preview", "Inset preview", "Show Inner Screen", "Image", "Bend", "Lighting"].map { app.buttons[$0].firstMatch }.filter(\.exists) + [effect == "Color" ? app.buttons["Swap Colors"] : app.sliders.firstMatch]
                XCTAssertGreaterThan(app.buttons["Color"].firstMatch.frame.minX - window.minX, 20)
                XCTAssertGreaterThan(window.maxX - app.buttons["Lighting"].frame.maxX, 20)
                for (i, part) in parts.enumerated() {
                    XCTAssert(window.contains(part.frame) && part.isHittable, "\(name) \(effect) \(part.debugDescription)")
                    for other in parts[(i + 1)...] { XCTAssertFalse(part.frame.intersects(other.frame), "\(name) \(effect) \(part.label) \(other.label)") }
                }
            }
        }
    }

    /// Drags the middle color's dot down the preview, as far as it goes.
    @MainActor private func moveMiddle(_ app: XCUIApplication, by down: CGFloat) {
        let dot = app.descendants(matching: .any)["Middle color"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        dot.press(forDuration: 0.05, thenDragTo: dot.withOffset(CGVector(dx: 0, dy: min(down, app.windows.firstMatch.frame.maxY - 20 - dot.screenPoint.y))), withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    @MainActor private func drag(_ on: XCUIElement, from: (Double, Double), to: (Double, Double)) {
        on.coordinate(withNormalizedOffset: CGVector(dx: from.0, dy: from.1))
            .press(forDuration: 0.05, thenDragTo: on.coordinate(withNormalizedOffset: CGVector(dx: to.0, dy: to.1)), withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    /// Brings a slider's thumb slowly to `at`, 0 to 1, from a way off. A drag here ends a little past where it is sent, so the next is aimed that much short.
    @MainActor private func slide(_ slider: XCUIElement, to at: Double) {
        let thumb = 38 / slider.frame.width
        func go(_ to: Double) {
            let now = slider.normalizedSliderPosition
            let from = thumb / 2 + now * (1 - thumb)
            func place(_ x: Double) -> XCUICoordinate { slider.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)) }
            place(from).press(forDuration: 0.1, thenDragTo: place(from + (to - now) * (1 - thumb)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        var aim = at
        for _ in 0..<6 {
            if abs(slider.normalizedSliderPosition - at) < 0.2 { go(at > 0.5 ? at - 0.4 : at + 0.4) }
            go(aim)
            let off = slider.normalizedSliderPosition - at
            if abs(off) < 0.005 { return }
            aim -= off
        }
    }

    /// The number a value starts with.
    private func across(_ value: String) -> Int { Int(value.prefix { $0.isNumber })! }
    @MainActor private func percent(_ slider: XCUIElement) -> Int { across(slider.value as! String) }

    /// A link's wallpaper takes the place of this one once the person says so, and its image comes from the web. Needs the network.
    @MainActor func testALinkOpensWithItsImage() {
        let app = XCUIApplication()
        app.launchEnvironment["_XCAppClipURL"] = "https://wallpaper.fyi/edit?colors=0.8-0.155-62,0.4-0.135-300&texture=linen&image=https://www.gstatic.com/webp/gallery/1.jpg&blend=darken&zoom=1.5"
        app.launch()
        XCTAssert(app.alerts.buttons["Replace"].waitForExistence(timeout: 10))
        shoot("1 asked")
        app.alerts.buttons["Replace"].tap()
        XCTAssertEqual(app.buttons["Texture"].value as? String, "On")
        XCTAssert(app.sliders["Image blur"].waitForExistence(timeout: 30))
        sleep(2)
        shoot("2 image")
        app.buttons["More"].tap()
        XCTAssert(app.buttons["Share Link"].waitForExistence(timeout: 3))
        shoot("3 more")
        app.buttons["Share Link"].tap()
        sleep(4)
        shoot("4 share")
    }

    /// Opens the editor with nothing on the colors.
    @MainActor private func start() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        XCTAssert(app.buttons["Color"].firstMatch.waitForExistence(timeout: 10))
        reset(app)
        return app
    }

    @MainActor private func reset(_ app: XCUIApplication) {
        app.buttons["More"].tap()
        app.buttons["Reset Wallpaper…"].tap()
        app.alerts.buttons["Reset"].tap()
        XCTAssert(app.alerts.firstMatch.waitForNonExistence(timeout: 3))
    }

    /// Turns the selected effect on or off.
    @MainActor private func flip(_ effect: String, _ app: XCUIApplication) {
        app.switches[effect].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    @MainActor private func choose(_ gradient: String, _ app: XCUIApplication) {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gradient: '")).firstMatch.tap()
        app.buttons[gradient].firstMatch.tap()
        XCTAssert(app.buttons["Gradient: \(gradient)"].waitForExistence(timeout: 3))
    }

    @MainActor private func shoot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
