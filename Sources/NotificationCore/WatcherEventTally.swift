// Sources/NotificationCore/WatcherEventTally.swift
import Foundation

/// A count of what the banner watcher was told and what it read, kept so that a banner that was missed can be
/// explained afterwards.
///
/// On 2026-12-11 the running app missed one of two banners that arrived together, twice, and five of its own
/// self-tests, over about three quarters of an hour, and then missed nothing. The watcher's log held one line, that
/// it had attached, so nothing could say whether Notification Centre had sent no event for those banners, or had
/// sent one and the read found nothing. This is that evidence: one line for each burst of events, written a few
/// seconds after the burst began, saying how many events of each kind came, how many reads were made, how many of
/// them could not read the windows, and how many banners were read for the first time or had no text.
///
/// It holds numbers and nothing else. No text of a notification, no name of an app and no identifier reaches it, so
/// its line can be written to the log unredacted, as the watcher's other lines are.
public struct WatcherEventTally: Equatable, Sendable {
    /// The kinds of event the watcher asks Notification Centre for, and one for any other name.
    public enum Event: String, CaseIterable, Sendable {
        case windowCreated = "AXWindowCreated"
        case windowMoved = "AXWindowMoved"
        case elementDestroyed = "AXUIElementDestroyed"
        case layoutChanged = "AXLayoutChanged"
        case other = ""

        /// The kind an accessibility notification of this name is.
        public init(name: String) {
            self = Event(rawValue: name) ?? .other
        }

        /// The word the line has for this kind.
        var word: String {
            switch self {
            case .windowCreated: return "created"
            case .windowMoved: return "moved"
            case .elementDestroyed: return "destroyed"
            case .layoutChanged: return "layout"
            case .other: return "other"
            }
        }
    }

    /// How long after the first event of a burst its line is written. A banner is on screen for about five seconds,
    /// so two that arrive together and the events of both going away fall in one line, and a noisy hour writes at
    /// most six lines a minute.
    public static let reportDelay: TimeInterval = 10

    private var events: [Event: Int] = [:]
    private var reads = 0
    private var failedReads = 0
    private var newBanners = 0
    private var emptyBanners = 0

    public init() {}

    /// Whether nothing has been counted since the last line.
    public var isEmpty: Bool {
        events.isEmpty && reads == 0 && failedReads == 0 && newBanners == 0 && emptyBanners == 0
    }

    /// Counts one event. True when it is the first thing counted since the last line, which is when the watcher sets
    /// the line to be written.
    @discardableResult
    public mutating func note(_ event: Event) -> Bool {
        let first = isEmpty
        events[event, default: 0] += 1
        return first
    }

    /// Counts one read of Notification Centre's windows: how many banners it read for the first time, and how many it
    /// found with no text. True when it is the first thing counted since the last line.
    @discardableResult
    public mutating func noteRead(new: Int, empty: Int) -> Bool {
        let first = isEmpty
        reads += 1
        newBanners += max(0, new)
        emptyBanners += max(0, empty)
        return first
    }

    /// Counts one read that could not get the windows at all. True when it is the first thing counted since the last
    /// line.
    @discardableResult
    public mutating func noteFailedRead() -> Bool {
        let first = isEmpty
        failedReads += 1
        return first
    }

    /// The line for what has been counted, and a fresh count; nothing when nothing has been counted. Every kind of
    /// event is named, at zero too, since an event that did not come is what the line is read for.
    public mutating func report() -> String? {
        guard !isEmpty else { return nil }
        let kinds = Event.allCases.filter { $0 != .other || events[.other] != nil }
            .map { "\($0.word)=\(events[$0] ?? 0)" }
            .joined(separator: " ")
        let line = "events: \(kinds); reads=\(reads) unreadable=\(failedReads); banners new=\(newBanners) empty=\(emptyBanners)"
        self = WatcherEventTally()
        return line
    }
}
