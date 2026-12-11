// Sources/NotificationCore/SoundJoin.swift
import Foundation

/// Parts put end to end as one sound (sound editor phase 2 plan, Rulings 4 and 12, and Task 7).
///
/// A join is a new sound and never an edit: the parts are plain samples, each written once into the result, one after
/// another, and nothing is ever added to anything. Two sounds are not played over one another (Ruling 4).
///
/// **The parts that are heard are brought to one peak.** A sound of the user's that is quiet and a pattern that is
/// not would otherwise make a sound whose one half is lost when the player brings the whole to its peak. So where
/// two or more parts are audio, each is scaled so that its own peak is `levelledPeak`, by at most the boost the
/// player would give a quiet file (`Loudness.maximumBoostDB`), so that a part that is nearly nothing stays quieter
/// than the rest and is not turned into its own hiss. A join with one part of audio is that part as it is: there is
/// nothing to bring it level with, and a pattern made alone is then the samples it always was.
///
/// **What is refused is refused whole.** No parts; no part that is heard; a part of audio with nothing to hear in it,
/// or with a sample that is not a number; and parts that come to more than a sound may be. Nothing is cut short to
/// fit and nothing is left out: the answer says which part, and the sheet says so.
public enum SoundJoin {
    /// What a join is held to.
    public enum Limits {
        /// The most parts a join may have. A list longer than this is not an alert anyone could tell from another.
        public static let mostParts = 8
        /// How long a silence between parts may be, in seconds.
        public static let silenceSeconds: ClosedRange<Double> = 0.05...5
        /// What a silence is when it is added, and what one that is not a number becomes.
        public static let fallbackSilenceSeconds = 0.25
        /// How far a silence's length moves with a step of its control.
        public static let silenceStepSeconds = 0.05
        /// The longest the whole may be, in frames: what any sound may be saved at.
        public static var longestFrames: Int { SoundRecipe.savableFrames }
    }

    /// The peak each part of audio is brought to where there are two or more: the peak a pattern is rendered at, so
    /// that a pattern beside a sound is the pattern as it is.
    public static let levelledPeak: Float = PulseDesign.Shape.peak

    /// A part as the sheet lists it: the sheet's own pattern, a sound by its name, a silence, or a word that was
    /// spoken (Task 8).
    public enum Part: Equatable, Sendable {
        case pattern
        case sound(String)
        case silence(seconds: Double)
        case word(SoundWord.Spoken)

        /// How long the part is when it is a silence, and nil when it is not one.
        public var silenceSeconds: Double? {
            if case .silence(let seconds) = self { return seconds }
            return nil
        }

        /// Whether the part is heard, which a silence is not.
        public var isAudio: Bool {
            if case .silence = self { return false }
            return true
        }
    }

    /// A part as what is put end to end: samples, or frames of nothing.
    public enum Piece: Equatable, Sendable {
        case audio(SampleBuffer)
        case silence(frames: Int)

        /// How many frames the piece is.
        public var frameCount: Int {
            switch self {
            case .audio(let samples): return samples.frameCount
            case .silence(let frames): return max(frames, 0)
            }
        }
    }

    /// Why parts were not joined. A part is counted from 0, as the list holds it.
    public enum Failure: Error, Equatable, Sendable {
        /// There are no parts.
        case noParts
        /// Every part is a silence.
        case onlySilence
        /// A part of audio has nothing in it that would be heard.
        case nothingToHear(part: Int)
        /// A part of audio has a sample that is not a number.
        case notANumber(part: Int)
        /// The parts come to more than a sound may be: how many frames they come to.
        case tooLong(frames: Int)
    }

    /// A silence's length held to its range, and the fallback for one that is not a number.
    public static func silenceSeconds(_ seconds: Double) -> Double {
        guard seconds.isFinite else { return Limits.fallbackSilenceSeconds }
        // To the hundredth of a second, so that steps of a twentieth do not drift from what is shown.
        let held = min(max(seconds, Limits.silenceSeconds.lowerBound), Limits.silenceSeconds.upperBound)
        return (held * 100).rounded() / 100
    }

    /// How many frames the pieces come to, end to end.
    public static func frameCount(of pieces: [Piece]) -> Int {
        pieces.reduce(0) { $0 + $1.frameCount }
    }

    /// The pieces end to end as one stereo sound, or why not.
    public static func join(_ pieces: [Piece]) -> Result<SampleBuffer, Failure> {
        guard !pieces.isEmpty else { return .failure(.noParts) }
        var audioCount = 0
        for (index, piece) in pieces.enumerated() {
            guard case .audio(let samples) = piece else { continue }
            audioCount += 1
            guard samples.channels.allSatisfy({ $0.allSatisfy(\.isFinite) }) else { return .failure(.notANumber(part: index)) }
            guard Loudness.isAudible(peak: samples.peak) else { return .failure(.nothingToHear(part: index)) }
        }
        guard audioCount > 0 else { return .failure(.onlySilence) }
        let frames = frameCount(of: pieces)
        guard frames <= Limits.longestFrames else { return .failure(.tooLong(frames: frames)) }

        var left: [Float] = []
        var right: [Float] = []
        left.reserveCapacity(frames)
        right.reserveCapacity(frames)
        for piece in pieces {
            switch piece {
            case .silence(let count):
                left.append(contentsOf: repeatElement(0, count: max(count, 0)))
                right.append(contentsOf: repeatElement(0, count: max(count, 0)))
            case .audio(let samples):
                let gain = audioCount > 1 ? levelGain(forPeak: samples.peak) : 1
                let first = samples.channels[0]
                let second = samples.channelCount > 1 ? samples.channels[1] : first
                if gain == 1 {
                    left.append(contentsOf: first)
                    right.append(contentsOf: second)
                } else {
                    left.append(contentsOf: first.map { $0 * gain })
                    right.append(contentsOf: second.map { $0 * gain })
                }
            }
        }
        // Both channels were filled by the same counts, so this cannot fail.
        return .success(SampleBuffer(channels: [left, right])!)
    }

    /// What a part of audio with this peak is multiplied by to be brought to `levelledPeak`: never more than the
    /// boost the player gives a quiet file, and 1 for a part that is already there.
    public static func levelGain(forPeak peak: Float) -> Float {
        guard peak.isFinite, peak > 0 else { return 1 }
        let most = Float(pow(10, Loudness.maximumBoostDB / 20))
        return min(levelledPeak / peak, most)
    }
}

/// The list of parts the sheet that makes a sound holds (Task 7): which parts, in which order, and what may be done
/// to it. A value, so that every decision about the list is a test.
///
/// It opens as the pattern alone, which is the sheet as it was before a sound could be joined. There is one pattern
/// at most, the sheet's own (the owner's answer of 2026-12-11): a second pattern is made as a sound first and added
/// as one. The pattern can be removed, to join sounds alone, and added again.
public struct SoundJoinParts: Equatable, Sendable {
    /// One part of the list. The number is the part's own for as long as the sheet is open, so that a row is the same
    /// row after the list is put in another order.
    public struct Entry: Equatable, Sendable, Identifiable {
        public let id: Int
        public fileprivate(set) var part: SoundJoin.Part
    }

    public private(set) var entries: [Entry] = [Entry(id: 0, part: .pattern)]
    private var nextID = 1

    public init() {}

    // MARK: - What it is

    /// The parts in order.
    public var parts: [SoundJoin.Part] { entries.map(\.part) }

    /// The list is the pattern and nothing else: what the sheet makes is then the pattern as it always was.
    public var isPatternAlone: Bool { parts == [.pattern] }

    public var hasPattern: Bool { parts.contains(.pattern) }

    /// The numbers the words that are parts are kept under.
    public var wordKeys: Set<Int> {
        var keys: Set<Int> = []
        for case .word(let spoken) in parts { keys.insert(spoken.key) }
        return keys
    }

    /// The names of the sounds that are parts, each once, in the order they are first met.
    public var soundNames: [String] {
        var names: [String] = []
        for case .sound(let name) in parts where !names.contains(name) { names.append(name) }
        return names
    }

    /// Where a part is in the list, counted from 1 as a person counts, or nil for a part that is not there.
    public func position(of id: Int) -> Int? { index(of: id).map { $0 + 1 } }

    // MARK: - What may be done

    /// Whether another part may be added.
    public var canAdd: Bool { entries.count < SoundJoin.Limits.mostParts }

    /// Whether the pattern may be added: only when it is not there.
    public var canAddPattern: Bool { canAdd && !hasPattern }

    public func canMoveUp(_ id: Int) -> Bool {
        guard let index = index(of: id) else { return false }
        return index > 0
    }

    public func canMoveDown(_ id: Int) -> Bool {
        guard let index = index(of: id) else { return false }
        return index < entries.count - 1
    }

    // MARK: - Changing it

    /// Adds a sound at the end, and returns the part's number, or nil when no more may be added. A sound may be a
    /// part more than once.
    @discardableResult
    public mutating func addSound(_ name: String) -> Int? { add(.sound(name)) }

    /// The number the next part that is added will have: what a word spoken to be that part is kept under.
    public var upcomingID: Int { nextID }

    /// Adds a word that was spoken at the end, kept under the part's own number, and returns that number, or nil
    /// when no more may be added. A word may be a part more than once, each spoken for itself.
    @discardableResult
    public mutating func addWord(_ text: String, voiceName: String) -> Int? {
        add(.word(SoundWord.Spoken(key: nextID, text: text, voiceName: voiceName)))
    }

    /// Adds a silence at the end, of the length a silence starts at.
    @discardableResult
    public mutating func addSilence() -> Int? { add(.silence(seconds: SoundJoin.Limits.fallbackSilenceSeconds)) }

    /// Adds the pattern at the end, when it is not there.
    @discardableResult
    public mutating func addPattern() -> Int? {
        guard canAddPattern else { return nil }
        return add(.pattern)
    }

    private mutating func add(_ part: SoundJoin.Part) -> Int? {
        guard canAdd else { return nil }
        let id = nextID
        nextID += 1
        entries.append(Entry(id: id, part: part))
        return id
    }

    public mutating func remove(_ id: Int) {
        entries.removeAll { $0.id == id }
    }

    /// Moves a part one place towards the start.
    public mutating func moveUp(_ id: Int) {
        guard canMoveUp(id), let index = index(of: id) else { return }
        entries.swapAt(index, index - 1)
    }

    /// Moves a part one place towards the end.
    public mutating func moveDown(_ id: Int) {
        guard canMoveDown(id), let index = index(of: id) else { return }
        entries.swapAt(index, index + 1)
    }

    /// Sets how long a silence is, held to its range. A part that is not a silence is left as it is.
    public mutating func setSilenceSeconds(_ seconds: Double, for id: Int) {
        guard let index = index(of: id), case .silence = entries[index].part else { return }
        entries[index].part = .silence(seconds: SoundJoin.silenceSeconds(seconds))
    }

    private func index(of id: Int) -> Int? { entries.firstIndex { $0.id == id } }

    // MARK: - The sounds that may be added

    /// The sounds offered to be a part, each list in the order a person would look a name up in: the user's own, and
    /// macOS's without those a sound of the user's has the name of, since a rule that names one plays the user's.
    public static func offeredSounds(own: Set<String>, macOS: Set<String>) -> (own: [String], macOS: [String]) {
        func sorted(_ names: Set<String>) -> [String] {
            names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
        let taken = Set(own.map { $0.lowercased() })
        return (sorted(own), sorted(macOS.filter { !taken.contains($0.lowercased()) }))
    }

    // MARK: - As what is joined

    /// The parts as what is put end to end, with the pattern as it was rendered, each sound as it was read and each
    /// word as it was spoken, or the first sound or word that is not there.
    public func pieces(pattern: SampleBuffer, sounds: [String: SampleBuffer],
                       words: [Int: SampleBuffer] = [:]) -> Result<[SoundJoin.Piece], MissingSound> {
        var pieces: [SoundJoin.Piece] = []
        for part in parts {
            switch part {
            case .pattern: pieces.append(.audio(pattern))
            case .silence(let seconds): pieces.append(.silence(frames: SampleBuffer.frames(seconds: SoundJoin.silenceSeconds(seconds))))
            case .sound(let name):
                guard let samples = sounds[name] else { return .failure(MissingSound(name: name)) }
                pieces.append(.audio(samples))
            case .word(let spoken):
                // Named by nothing: what was typed is never put in a sentence.
                guard let samples = words[spoken.key] else { return .failure(MissingSound(name: "")) }
                pieces.append(.audio(samples))
            }
        }
        return .success(pieces)
    }

    /// A sound that is a part and has not been read, or a word that is one and was not spoken.
    public struct MissingSound: Error, Equatable, Sendable {
        public let name: String
    }
}

/// Why a sound could not be read to be a part of a join. The words a person reads for each are `PulseDesignText`'s.
public enum SoundPartFailure: Error, Equatable, Sendable {
    /// No sound of the name is there.
    case gone
    /// It is longer than a sound may be.
    case tooLong
    /// Anything else, with the reason the system gave.
    case unreadable(String)
}

/// Why the sheet's parts did not come to a sound: a part that was not read, or what the join refused.
public enum PulseJoinFailure: Error, Equatable, Sendable {
    case notRead(name: String)
    case join(SoundJoin.Failure)
}

/// What a render of the sheet's parts comes to: a sound, or why the parts are not one.
public typealias PulseJoinResult = Result<PulseDesignRendered, PulseJoinFailure>
