//
//  Screenshots.swift
//  BiggerNotesScreenshots
//
//  Created by Jeff Fredrickson on 9/30/25.
//

import XCTest

// Takes advantage of UI tests to produce screenshots for the App Store.
// Run scripts/screenshots.sh to take them on every required display size.
final class Screenshots: XCTestCase {
    let app = XCUIApplication()
    
    override func setUpWithError() throws {
        continueAfterFailure = false
        try setHinge()
        XCUIDevice.shared.orientation = .portrait
    }
    
    // Opens or closes an iPhone Duo as asked by scripts/screenshots.sh, to choose which display is used.
    func setHinge() throws {
        guard let position = ProcessInfo.processInfo.environment["SCREENSHOT_HINGE"], !position.isEmpty else { return }
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge, "This device has no hinge")
        hinge.angle = position == "open" ? .pi : 0
        sleep(2)
    }
    
    func screenshot(_ name: String) {
        sleep(1)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
    
    @MainActor
    func testNoteList() throws {
        XCUIDevice.shared.appearance = .dark
        
        app.launchArguments += ["-resetData", "-loadScreenshotData", "-screenshotVariation3"]
        app.launch()
        
        screenshot("Note List")
    }
    
    @MainActor
    func testNoteVariation1() throws {
        XCUIDevice.shared.appearance = .dark
        
        app.launchArguments += ["-resetData", "-loadScreenshotData", "-screenshotVariation1"]
        app.launch()
        
        app.staticTexts["00000000-0000-0000-0000-000000000000"].firstMatch.tap()
        screenshot("Note Variation 1")
    }
    
    @MainActor
    func testNoteVariation2() throws {
        XCUIDevice.shared.appearance = .light
        
        app.launchArguments += ["-resetData", "-loadScreenshotData", "-screenshotVariation2"]
        app.launch()
        
        app.staticTexts["00000000-0000-0000-0000-000000000001"].firstMatch.tap()
        screenshot("Note Variation 2")
    }
    
    @MainActor
    func testNoteVariation3() throws {
        XCUIDevice.shared.appearance = .light
        
        app.launchArguments += ["-resetData", "-loadScreenshotData", "-screenshotVariation3"]
        app.launch()
        
        app.staticTexts["00000000-0000-0000-0000-000000000002"].firstMatch.tap()
        screenshot("Note Variation 3")
    }
}
