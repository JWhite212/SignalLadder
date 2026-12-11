import XCTest
@testable import NotificationCore

/// The count the banner watcher keeps of what it was told and what it read, so that a missed banner can be explained
/// from the log: what it counts, when its line is due, what the line says, and that it holds numbers alone.
final class WatcherEventTallyTests: XCTestCase {
    func testAnEventIsKnownByTheNameAccessibilityGivesItAndAnyOtherNameIsOther() {
        XCTAssertEqual(WatcherEventTally.Event(name: "AXWindowCreated"), .windowCreated)
        XCTAssertEqual(WatcherEventTally.Event(name: "AXWindowMoved"), .windowMoved)
        XCTAssertEqual(WatcherEventTally.Event(name: "AXUIElementDestroyed"), .elementDestroyed)
        XCTAssertEqual(WatcherEventTally.Event(name: "AXLayoutChanged"), .layoutChanged)
        XCTAssertEqual(WatcherEventTally.Event(name: "AXFocusedWindowChanged"), .other)
        XCTAssertEqual(WatcherEventTally.Event(name: ""), .other)
    }

    func testNothingCountedGivesNoLine() {
        var tally = WatcherEventTally()
        XCTAssertTrue(tally.isEmpty)
        XCTAssertNil(tally.report())
    }

    func testOnlyTheFirstThingCountedSinceALineSaysTheLineIsToBeSet() {
        var tally = WatcherEventTally()
        XCTAssertTrue(tally.note(.windowCreated))
        XCTAssertFalse(tally.note(.layoutChanged))
        XCTAssertFalse(tally.noteRead(new: 1, empty: 0))
        XCTAssertFalse(tally.noteFailedRead())
        XCTAssertNotNil(tally.report())
        XCTAssertTrue(tally.noteRead(new: 0, empty: 0), "a read is a first thing too")
        _ = tally.report()
        XCTAssertTrue(tally.noteFailedRead(), "and so is a read that failed")
    }

    func testTheLineNamesEveryKindAtZeroTooAndTheReadsAndTheBanners() {
        var tally = WatcherEventTally()
        tally.note(.windowCreated)
        tally.note(.layoutChanged)
        tally.note(.layoutChanged)
        tally.note(.elementDestroyed)
        tally.noteRead(new: 2, empty: 0)
        tally.noteRead(new: 0, empty: 1)
        tally.noteFailedRead()
        XCTAssertEqual(tally.report(),
                       "events: created=1 moved=0 destroyed=1 layout=2; reads=2 unreadable=1; banners new=2 empty=1")
    }

    func testTwoBannersWithOneLayoutChangeBetweenThemReadAsThat() {
        // What a banner replacing a banner should leave: one window made, a layout change for the second, two read.
        var tally = WatcherEventTally()
        tally.note(.windowCreated)
        tally.noteRead(new: 1, empty: 0)
        tally.note(.layoutChanged)
        tally.noteRead(new: 1, empty: 0)
        XCTAssertEqual(tally.report(),
                       "events: created=1 moved=0 destroyed=0 layout=1; reads=2 unreadable=0; banners new=2 empty=0")
    }

    func testAnEventOfAnotherNameIsNamedOnlyWhenOneCame() {
        var tally = WatcherEventTally()
        tally.note(.other)
        XCTAssertEqual(tally.report(),
                       "events: created=0 moved=0 destroyed=0 layout=0 other=1; reads=0 unreadable=0; banners new=0 empty=0")
    }

    func testALineStartsTheCountAgain() {
        var tally = WatcherEventTally()
        tally.note(.windowMoved)
        _ = tally.report()
        XCTAssertTrue(tally.isEmpty)
        XCTAssertNil(tally.report())
        tally.note(.windowMoved)
        XCTAssertEqual(tally.report(),
                       "events: created=0 moved=1 destroyed=0 layout=0; reads=0 unreadable=0; banners new=0 empty=0")
    }

    func testACountBelowNothingIsNotTakenAway() {
        var tally = WatcherEventTally()
        tally.noteRead(new: -3, empty: -1)
        XCTAssertEqual(tally.report(),
                       "events: created=0 moved=0 destroyed=0 layout=0; reads=1 unreadable=0; banners new=0 empty=0")
    }

    func testTheLineIsNumbersAndFixedWordsAndNothingElse() {
        var tally = WatcherEventTally()
        for event in WatcherEventTally.Event.allCases { tally.note(event) }
        tally.noteRead(new: 7, empty: 3)
        let line = tally.report() ?? ""
        let words = line.components(separatedBy: CharacterSet(charactersIn: " ;:=")).filter { !$0.isEmpty }
        let fixed: Set<String> = ["events", "created", "moved", "destroyed", "layout", "other", "reads", "unreadable",
                                  "banners", "new", "empty"]
        for word in words { XCTAssertTrue(fixed.contains(word) || Int(word) != nil, word) }
    }

    func testTheLineIsWrittenTenSecondsAfterABurstBegins() {
        XCTAssertEqual(WatcherEventTally.reportDelay, 10)
    }

    // MARK: - The watcher

    private func watcher() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("Sources/NotificationCapture/AXBannerWatcher.swift"),
                          encoding: .utf8)
    }

    func testTheWatcherCountsEveryEventEveryReadAndEveryReadThatFailedAndWritesTheLineThroughItsOwnLog() throws {
        let code = try watcher()
        XCTAssertTrue(code.contains("count(tally.note(WatcherEventTally.Event(name: notification)))"),
                      "every event, before anything is decided about it")
        XCTAssertTrue(code.contains("count(tally.noteRead(new: read, empty: empty))"))
        XCTAssertTrue(code.contains("count(tally.noteFailedRead())"))
        XCTAssertTrue(code.contains("DispatchQueue.main.asyncAfter(deadline: .now() + WatcherEventTally.reportDelay)"))
        XCTAssertTrue(code.contains("if let line = self.tally.report() { self.log(line) }"),
                      "the line is the tally's own, which holds numbers alone, and goes where the watcher's lines go")
        XCTAssertEqual(code.components(separatedBy: "tally.report()").count - 1, 1)
    }
}
