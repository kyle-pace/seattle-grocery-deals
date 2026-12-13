import XCTest

/// Xcode's accessibility audit on every main screen of Grocery Deals.
///
/// Each test opens one screen with the app's Debug launch arguments (DebugArgs) and runs
/// performAccessibilityAudit. Issues are logged as `AUDIT | screen | type | issue | element` lines
/// and then fail the test, so a new problem shows up in the test report.
/// Run it in each mode by changing the simulator first, for example:
///   xcrun simctl ui booted appearance dark
///   xcrun simctl ui booted content_size accessibility-extra-extra-extra-large
///   xcrun simctl ui booted increase_contrast enabled
/// Build signed (Sign to Run Locally) so CloudKit doesn't stop the app at launch.
@MainActor
final class AccessibilityAudit: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarding", "skip"] + args
        app.launch()
        return app
    }

    /// Waits for the screen to settle, then audits it. `screen` names it in the log.
    private func audit(_ app: XCUIApplication, _ screen: String, wait: String? = nil) {
        if let wait { XCTAssertTrue(app.descendants(matching: .any)[wait].waitForExistence(timeout: 15), "\(screen): '\(wait)' never appeared") }
        sleep(2)
        var issues: [String] = []
        do {
            try app.performAccessibilityAudit { issue in
                let el = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \(Int($0.frame.minX)),\(Int($0.frame.minY)) \(Int($0.frame.width))x\(Int($0.frame.height))" } ?? "-"
                issues.append("AUDIT | \(screen) | \(issue.auditType) | \(issue.compactDescription) | \(el)")
                return true
            }
        } catch { issues.append("AUDIT | \(screen) | error | \(error) | -") }
        print("AUDIT-DONE | \(screen) | \(issues.count)")
        issues.forEach { print($0) }
        XCTAssertTrue(issues.isEmpty, "\(screen): \(issues.count) accessibility issue(s)")
    }

    func testThisWeek() { audit(launch([]), "This week", wait: "This week") }
    func testAisles() { audit(launch(["-tab", "Aisles"]), "Aisles", wait: "Aisles") }
    func testStores() { audit(launch(["-tab", "Stores"]), "Stores", wait: "Stores") }
    func testStorePage() { audit(launch(["-tab", "Stores", "-store", "uwajimaya"]), "Store page", wait: "Uwajimaya") }
    func testSearch() { audit(launch(["-tab", "Search"]), "Search") }
    func testDealHalf() { audit(launch(["-deal", "butter"]), "Deal sheet (half)") }
    func testDealFull() { audit(launch(["-deal", "butter", "-dealDetent", "large"]), "Deal sheet (full)") }
    func testSettings() { audit(launch(["-open", "settings"]), "Settings", wait: "Settings") }
    func testSettingsYourList() { audit(launch(["-open", "settings", "-scroll", "list"]), "Settings, Your list", wait: "Settings") }
    func testTips() { audit(launch(["-sheet", "tips", "-TipJarDemo"]), "Tip sheet") }
    func testWelcome() {
        let app = XCUIApplication()
        app.launchArguments = ["-sgd.dev.showOnboarding", "YES"]
        app.launch()
        audit(app, "Welcome", wait: "Get started")
    }

    /// With items on the list, the trip plan ("Plan my trip") opens on the List tab, so this covers both.
    func testList() {
        audit(launch(["-tab", "List", "-listSample", "napa cabbage,tofu,butter,oranges"]), "List and trip plan", wait: "List")
    }

    func testGetInTouch() {
        let app = launch(["-open", "settings"])
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Report a problem'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        audit(app, "Get in touch", wait: "Get in touch")
    }
}
