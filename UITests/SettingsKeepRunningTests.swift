import XCTest

/// Settings > Keep running (fork only). What it does is covered on the iPhone: location isn't in the
/// package's tests. Not flipped here, since that brings up iOS's location prompt.
final class SettingsKeepRunningTests: TetherUITestCase {
    static let footer = "A call, Siri or an alarm can take the silent sound for a while, and iOS may suspend Tether then. Location keeps it going. It uses rough location from cell towers, which costs a little battery, and Tether never reads or keeps it. Pick Allow While Using App, then Always when iOS asks, so Start Tether works in the background too."

    func testKeepRunningWithLocationIsASwitchOffAtFirst() throws {
        launch(.sharing)
        openSettings()
        let toggle = reveal(app.switches["sharing.location"].firstMatch)
        XCTAssertTrue(toggle.label.hasPrefix("Keep running with location"), toggle.label)
        XCTAssertEqual(value(of: toggle), "0", "off at first")
        XCTAssertTrue(sectionHeader("Keep running").exists)
        XCTAssertEqual(showHelp("location", "location.footer").label, Self.footer)
        try audit(only: "location.")
        try audit(only: "sharing.location")
    }
}
