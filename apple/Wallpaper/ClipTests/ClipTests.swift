import XCTest

final class ClipTests: XCTestCase {
    private static let link = "https://wallpaper.fyi/edit?colors=0.8-0.155-62&texture="

    /// A link's wallpaper is shown, and the same link later doesn't undo what was made since; another does.
    @MainActor func testALinkOpensItsWallpaper() {
        // Never opened before, so the clip hasn't kept it.
        let depth = Int.random(in: 100...899)
        let app = open("damask&depth=0.\(depth)&lighting=0.5")
        XCTAssertEqual(app.buttons["Texture"].value as? String, "On")
        XCTAssertEqual(app.buttons["Lighting"].value as? String, "On")
        sleep(2)
        shoot("1 link")
        app.buttons["Texture"].tap()
        app.buttons["Remove Texture"].tap()
        XCTAssertEqual(app.buttons["Texture"].value as? String, "Off")
        sleep(1)

        let again = open("damask&depth=0.\(depth)&lighting=0.5")
        XCTAssertEqual(again.buttons["Texture"].value as? String, "Off")

        let another = open("linen&depth=0.\(depth)")
        XCTAssertEqual(another.buttons["Texture"].value as? String, "On")
        XCTAssertEqual(another.buttons["Lighting"].value as? String, "Off")
        another.buttons["Texture"].tap()
        XCTAssert(another.buttons["Texture: Linen"].waitForExistence(timeout: 3))
    }

    /// The clip shares the picture and offers the full app for what it can't do.
    @MainActor func testItSharesAndOffersTheApp() {
        let app = open("reeded")
        XCTAssertFalse(app.buttons["Save to Photos"].exists)
        XCTAssertFalse(app.buttons["More"].exists)
        app.buttons["Share"].tap()
        let copy = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Copy'")).firstMatch
        XCTAssert(copy.waitForExistence(timeout: 20))
        sleep(1)
        shoot("1 share")
        XCTAssertFalse(app.descendants(matching: .any)["Save Image"].exists)
        copy.tap()
        XCTAssert(app.buttons["Set Wallpaper"].waitForExistence(timeout: 5))
        app.buttons["Set Wallpaper"].tap()
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Get the app'")).firstMatch.waitForExistence(timeout: 5))
        sleep(2)
        shoot("2 offer")
    }

    /// The system's picker gives the clip a photo.
    @MainActor func testAPhotoIsChosen() {
        let app = open("reeded&depth=0.61")
        app.buttons["Image"].tap()
        app.buttons["Choose Photo…"].tap()
        sleep(4)
        app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '")).firstMatch.tap()
        XCTAssert(app.sliders["Image blur"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons["Image"].firstMatch.value as? String, "On")
        sleep(2)
        shoot("1 photo")
    }

    @MainActor private func open(_ surface: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["_XCAppClipURL"] = Self.link + surface
        app.launch()
        XCTAssert(app.buttons["Color"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        return app
    }

    @MainActor private func shoot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
