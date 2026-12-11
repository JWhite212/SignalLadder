// Sources/AlertAudio/AlertPlayer.swift
// @preconcurrency: in the macOS 26.5 SDK (Xcode 26.6), AVAudioConverter's input block is
// @Sendable and AVAudioPCMBuffer is not Sendable, so returning a buffer from
// it is an error under -warnings-as-errors. The converter is now SoundDecoding's,
// which says why that is safe; the import is left as it was, since this file still
// handles those buffers.
@preconcurrency import AVFoundation
import AudioToolbox
import NotificationCore
import os

/// Plays a rule's sound: level-matched, gain-applied, limited, and reported.
///
/// The graph is the spec's (§5.16), with speech beside the sound:
///
///     player → EQ ────────┐
///                         ├→ alert mixer → Apple PeakLimiter → main mixer
///     speech → speech EQ ─┘
///
/// It is wired once. Every sound is converted to one internal format when
/// first loaded, so a new sound never re-plumbs the graph mid-alert, and its
/// peak is measured on the converted audio — what is actually played. Sound
/// and speech meet ahead of the one limiter: each keeps its own gain, and
/// both share one safety net.
///
/// The engine runs only while a sound plays. A running engine holds the output
/// device awake, which would break the app's near-zero idle cost; starting it
/// on demand adds a few milliseconds to an alert, and nothing to the hours
/// between alerts.
///
/// A new sound interrupts one still playing (§5.15): two alarms at once is
/// noise, not information.
///
/// Sounds are prepared when the rules load, not when an alert fires: decoding
/// then happens off the capture path, and a file that cannot play is a rule
/// problem reported at load rather than silence at the incident.
@MainActor
public final class AlertPlayer {
    public struct Report: Equatable, Sendable {
        /// The name as the library knows it, e.g. "Glass" for a rule's "glass".
        public let sound: String
        /// Level-matching plus the rule's gain.
        public let appliedGainDB: Double
        public let output: OutputState
    }

    public struct SpeechReport: Equatable, Sendable {
        /// The voice's own name, e.g. "Daniel".
        public let voiceName: String
        /// Level-matching plus the rule's gain.
        public let appliedGainDB: Double
        /// False when the voice had not been measured yet, so it spoke at the
        /// default level, which errs quiet.
        public let calibrated: Bool
        public let output: OutputState
    }

    /// What a sound-and-speech alert did with each part. Each is attempted
    /// whether or not the other could be: a voice that has gone must not
    /// silence the sound, nor a missing sound the speech.
    public struct CombinedReport: Equatable, Sendable {
        public let sound: Result<Report, Failure>
        public let speech: Result<SpeechReport, Failure>
    }

    public enum Failure: Error, Equatable, CustomStringConvertible {
        case soundNotFound(String)
        case unreadable(sound: String, reason: String)
        /// The file's audio is below the silence floor: "played" would be a
        /// report of something nobody could hear.
        case silent(String)
        /// Longer than `maximumSeconds`. Every sound is decoded whole into
        /// memory, so a long file dropped into the Sounds folder by mistake
        /// would cost the app gigabytes at the moment it most needs to work.
        case tooLong(String)
        case engineFailed(String)
        /// A test sound was asked for while a real alert was playing.
        case alertPlaying
        case voiceNotFound(String)
        /// The voice renders audio that cannot be brought to the speech format.
        case voiceUnplayable(String)
        /// A voice's level could not be measured in time. It still speaks, at
        /// the default level, and is measured again next time.
        case calibrationTimedOut(String)

        public var description: String {
            switch self {
            case .soundNotFound(let name): return "sound \"\(name)\" was not found"
            case .unreadable(let name, let reason): return "sound \"\(name)\" could not be read: \(reason)"
            case .silent(let name): return "sound \"\(name)\" is silent"
            case .tooLong(let name): return "sound \"\(name)\" is longer than \(Int(AlertPlayer.maximumSeconds)) seconds"
            case .engineFailed(let reason): return "the audio engine failed: \(reason)"
            case .alertPlaying: return "an alert is playing — try again when it has finished"
            case .voiceNotFound(let id): return "voice \"\(id)\" is not installed"
            case .calibrationTimedOut(let id): return "voice \"\(id)\" could not be measured in time"
            case .voiceUnplayable(let id): return "voice \"\(id)\" renders audio that cannot be played"
            }
        }
    }

    /// Live plays through the default output device. Offline renders into
    /// memory and never reaches a speaker, so the real graph can be tested.
    enum Mode { case live, offline }

    /// An alert is a sound, not a recording. Anything longer is refused
    /// before it is decoded.
    nonisolated public static let maximumSeconds: Double = 30

    /// One internal format for every sound: the graph is connected once.
    static let format = SoundDecoding.format

    /// Speech's format: float32, 22,050 Hz, mono — what Apple's own voices
    /// render (measured). Eloquence voices render at 16,000 Hz and are
    /// converted to it before they are scheduled.
    static let speechFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 22_050,
                                            channels: 1, interleaved: false)!

    private let library: SoundLibrary
    private let readOutput: () -> OutputState
    let mode: Mode

    let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: 0)
    private let speechPlayer = AVAudioPlayerNode()
    private let speechEQ = AVAudioUnitEQ(numberOfBands: 0)
    private let alertMixer = AVAudioMixerNode()
    private let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0, componentFlagsMask: 0))

    private var cache: [URL: (buffer: AVAudioPCMBuffer, peak: Float)] = [:]

    /// Reads an opened sound whole and brings it to the graph's format. A test makes it wait, to hold the
    /// player in the middle of a read, and looks at the sounds folder's lock from another thread.
    var decode: (AVAudioFile) throws -> AVAudioPCMBuffer = { try SoundDecoding.decode($0, maximumSeconds: AlertPlayer.maximumSeconds) }

    /// When a part counts as finished: once heard, live. Offline nothing is
    /// ever played back, so "played back" never fires; there, rendered is the
    /// nearest thing a test can observe.
    private var completion: AVAudioPlayerNodeCompletionCallbackType {
        mode == .live ? .dataPlayedBack : .dataRendered
    }
    /// Bumped once per alert, so the end of an interrupted one does not stop
    /// the engine under the alert that interrupted it.
    private(set) var generation = 0

    /// Parts of the current alert still to finish: a sound, speech, or both.
    private var partsPlaying = 0

    /// Whether the sound playing now is a real alert — as opposed to a test
    /// sound, or nothing. A test sound is refused while it is: trying out a
    /// sound in the editor must never cut off the alert it is being set up
    /// for. Cleared when the alert finishes, the output changes, or it is
    /// silenced.
    public private(set) var isPlayingAlert = false
    nonisolated(unsafe) private var configurationObserver: NSObjectProtocol?
    nonisolated(unsafe) private var voicesObserver: NSObjectProtocol?

    /// The installed voices, listed once and kept. Listing them took 44 to 52 ms
    /// a call (184 voices, macOS 27.2, measured 2026-10-16), on the main actor,
    /// and every spoken alert, repeat and test asked for the list before any
    /// audio was scheduled. The list is dropped when the rules are prepared
    /// again and when macOS says the voices changed, and made again whenever a
    /// voice is not in it, so a voice installed since is never reported
    /// missing because the list is old, and whenever a voice in it is no
    /// longer found by its identifier (`listedVoice`), so one removed since is
    /// reported missing as it was before the list was kept.
    private var listedVoices: [AVSpeechSynthesisVoice]?

    // MARK: Speech state

    /// The synthesizer alerts and tests speak through, held for the app's
    /// lifetime. The first speech after a quiet spell takes up to ~2.5 s to
    /// start; a held synthesizer was heard within 130 ms after 30 minutes idle
    /// (measured).
    private var speaker: AVSpeechSynthesizer?
    /// The synthesizer voices are measured on, also held. Apart from the
    /// speaker because a synthesizer says one thing at a time: an alert
    /// sharing it would wait behind a calibration, or be lost behind one that
    /// hung. Holding it also keeps the process's speech service started.
    private var calibrator: AVSpeechSynthesizer?
    /// The synthesizer a word is spoken on to be a part of a made sound (sound editor phase 2 plan, Ruling 13), also
    /// held. Its own, so that an alert's speech never waits behind a word and a word never waits behind a measurement.
    private var wordSpeaker: AVSpeechSynthesizer?
    /// Ends the word that is being spoken, if one is: a new word does this first, so that a word no one waits on any
    /// more (its sheet has closed) is never ahead of it on the synthesizer, and its stop never takes the new word too.
    /// True when it ended one, and false when the last word had already ended.
    private var endWordInFlight: (() -> Bool)?
    /// Hears from a synthesizer that an utterance is over, and says so on the main actor after every buffer that came
    /// before it. Only an utterance that finished is passed on: one that was stopped is not. The word's
    /// synthesizer has one and the speaker and the calibrator share another, since on some macOS this is the only word
    /// that an utterance has ended.
    private final class WordEnd: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
        /// Set and read on the main actor only.
        var onFinish: ((AVSpeechUtterance) -> Void)?

        /// The utterances waited on one by one, each with what ends it. On the main actor only.
        private var waits: [(utterance: AVSpeechUtterance, finish: () -> Void)] = []

        /// Has `finish` called once if the synthesizer says this utterance is over.
        func wait(for utterance: AVSpeechUtterance, _ finish: @escaping () -> Void) {
            waits.append((utterance, finish))
        }

        /// Stops waiting on an utterance: it was given up, or it was cut off.
        func forget(_ utterance: AVSpeechUtterance) {
            waits.removeAll { $0.utterance === utterance }
        }

        private func end(_ utterance: AVSpeechUtterance) {
            let finish = waits.first { $0.utterance === utterance }?.finish
            forget(utterance)
            finish?()
        }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            AlertPlayer.onMain { self.onFinish?(utterance) }
            // Behind every buffer already on its way to the main actor, wherever this was called from: `onMain` runs
            // at once on the main thread, and a count of what an utterance gave, read ahead of its last buffers,
            // would be too low.
            AlertPlayer.onMainATurnLater { self.end(utterance) }
        }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
            AlertPlayer.onMain { self.forget(utterance) }
        }
    }
    /// One for the life of the process, so that a synthesizer never outlives the delegate it was given: a synthesizer
    /// is kept past its player on purpose (see `renderWord`), and its delegate went with the player.
    private static let wordEnd = WordEnd()
    /// The speaker's and the calibrator's, of every player: each utterance written to either is waited on by itself
    /// (`wait(for:_:)`), so any number can be in flight. For the life of the process for the same reason as the word's:
    /// the speech service can go on with a synthesizer after its player has gone.
    private static let speechEnd = WordEnd()
    /// How long a voice is given to speak a word before the word is given up.
    var wordStallTimeout: TimeInterval = SoundWord.Limits.mostSeconds
    /// Each voice's peak, from one silent render of `calibrationPhrase`.
    private(set) var speechPeaks: [String: Float] = [:]
    /// Voices whose audio could not be brought to the speech format.
    private(set) var unplayableVoices: Set<String> = []
    private var calibrations: [String: Task<Void, Error>] = [:]
    /// Counted, so a test can prove a voice is measured once.
    private(set) var calibrationRenders = 0
    /// What the speaker is saying, as a token: an alert, a test or a warm-up;
    /// 0 when it is saying nothing. A new alert cuts off whatever it is, and
    /// only the utterance holding the token may clear it.
    private(set) var speakerOccupant = 0
    private var lastOccupant = 0
    /// How long speech may go without finishing before its part of the alert
    /// is ended anyway. Rendering runs at least 13 times faster than real
    /// time and a line is capped at 240 characters, so even a cold start
    /// finishes well inside it.
    var speechStallTimeout: TimeInterval = 15
    /// Counted, so a test can tell a line that was written a second time (see `startSpeech`).
    private(set) var linesWrittenAgain = 0
    /// How much of a line the delegate may end it on and it still be taken as a line that a stop landed on: under
    /// this much audio nothing was heard, with any voice, so writing it again cannot say a line twice. The fault is
    /// one frame (0.05 ms of Daniel), and the shortest lines tried give 0.4 s and more.
    static let tooShortToHear: TimeInterval = 0.005
    /// How many times the calibrator has been stopped. A measurement notes it when it is written, and one that ends
    /// after a later stop is not believed (see `measure`).
    private(set) var calibratorStops = 0
    /// The alert whose speech last ended, so a test can wait for it.
    private(set) var lastSpeechEnded: Int?
    /// Called with every spoken alert's latency, for tests.
    var onSpeechLatency: ((_ seconds: Double, _ calibrated: Bool) -> Void)?

    static let calibrationPhrase = "This is how loud this voice speaks."
    private static let speechLog = Logger(subsystem: "com.jamiewhite.signalladder", category: "speech")

    public convenience init(library: SoundLibrary = SoundLibrary(),
                            readOutput: @escaping () -> OutputState = OutputState.current) {
        self.init(library: library, readOutput: readOutput, mode: .live)
    }

    init(library: SoundLibrary, readOutput: @escaping () -> OutputState, mode: Mode) {
        self.library = library
        self.readOutput = readOutput
        self.mode = mode
        for node in [player, eq, speechPlayer, speechEQ, alertMixer, limiter] as [AVAudioNode] {
            engine.attach(node)
        }
        engine.connect(player, to: eq, format: Self.format)
        engine.connect(eq, to: alertMixer, fromBus: 0, toBus: 0, format: Self.format)
        engine.connect(speechPlayer, to: speechEQ, format: Self.speechFormat)
        engine.connect(speechEQ, to: alertMixer, fromBus: 0, toBus: 1, format: Self.speechFormat)
        engine.connect(alertMixer, to: limiter, format: Self.format)
        engine.connect(limiter, to: engine.mainMixerNode, format: Self.format)
        if mode == .offline {
            try? engine.enableManualRenderingMode(.offline, format: Self.format, maximumFrameCount: 4096)
        }

        // A change of output device or its format stops the engine. Posted on
        // an audio thread, so the work hops to the main actor.
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.outputChanged() }
        }

        // A voice added or removed in System Settings, or by an app.
        voicesObserver = NotificationCenter.default.addObserver(
            forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: nil
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.voicesChanged() }
        }
    }

    deinit {
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        if let voicesObserver { NotificationCenter.default.removeObserver(voicesObserver) }
    }

    /// Stops whatever is playing and starts nothing, leaving the state between
    /// alerts. For the app to call once the last escalation is acknowledged,
    /// when nothing else is escalating (M4 plan, ruling 8, Task 5): a new
    /// alert already cuts off the last, but there was no way to stop without
    /// starting another. It stops whatever is playing, whoever started it,
    /// so a caller must know the sound is the escalation's.
    public func silence() {
        stopEverything()
    }

    /// The device went away or changed. Resets to the state between alerts —
    /// engine stopped, player stopped, nothing pending — so the next alert
    /// starts cleanly on whatever the output now is, instead of trusting flags
    /// the change may have left stale.
    func outputChanged() {
        stopEverything()
        if mode == .live {
            // Picks up the new device's format; the rest of the graph is
            // fixed at `format` and needs nothing.
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
        }
    }

    /// Engine stopped, both players stopped, the speaker released, nothing
    /// owed. A completion still owed by what was cut off is disowned by the
    /// generation bump.
    private func stopEverything() {
        generation += 1
        isPlayingAlert = false
        partsPlaying = 0
        player.stop()
        speechPlayer.stop()
        engine.stop()
        stopSpeakerIfOccupied()
    }

    /// Decodes, converts and measures `name` now, so an alert never waits on
    /// the disk. Throws what `play` would: a sound that cannot be heard is
    /// refused here, where the rule can be reported.
    public func prepare(sound name: String) throws {
        _ = try resolve(name, ruleGainDB: 0)
    }

    /// Drops every decoded sound, and the list of voices. Called before the
    /// rules are prepared again, so a file edited since is read afresh, a sound
    /// no rule uses is not held in memory, and the voices are listed afresh.
    public func forgetPreparedSounds() {
        cache.removeAll()
        listedVoices = nil
    }

    private func voicesChanged() {
        listedVoices = nil
    }

    /// Plays `name` for a rule asking for `ruleGainDB`, and reports what was
    /// done. Throws rather than returning quietly whenever the sound could not
    /// be made audible — a failure must be recorded as one.
    ///
    /// A real alert: it cuts off a test sound, and nothing cuts it off but
    /// another alert.
    @discardableResult
    public func play(sound name: String, ruleGainDB: Double) throws -> Report {
        try start(name, ruleGainDB: ruleGainDB, isAlert: true)
    }

    /// Plays a rule's sound so the user can judge it — through the same graph,
    /// at the same level-matching and gain, so it sounds like the real thing
    /// (§7.5). Refused while a real alert plays. Recorded nowhere.
    @discardableResult
    public func testSound(_ name: String, ruleGainDB: Double) throws -> Report {
        guard !isPlayingAlert else { throw Failure.alertPlaying }
        return try start(name, ruleGainDB: ruleGainDB, isAlert: false)
    }

    // MARK: - The sound editor's preview

    /// A sound in the editor, played through the graph an alert is played through, so that it is heard as the
    /// alert will be. It is a test like `testSound` and shares its rules: it is refused while a real alert plays
    /// (Ruling 7 of the sound editor plan), a real alert cuts it off as it cuts off any test, and nothing is
    /// recorded of it, in the Inspector or anywhere.
    ///
    /// `gainDB` is the gain the *whole* sound is given as an alert, which the caller works out from the whole
    /// sound's peak with `Loudness.appliedGainDB`, and it is applied as it is given. The player does not measure
    /// what it is handed: a quiet part of a loud sound is heard as quiet as it is in the whole, and is not
    /// raised to a peak of its own. A gain that is not a number plays as silence, and the graph's own range
    /// holds one that is too large or too small.
    ///
    /// It plays from `frame` to the end of `samples`, once, or, given a `loop` range, from `frame` to the end
    /// of the range and then round the range until it is stopped. A start outside the range begins at the range's
    /// start. Both are held to the sound, so a range that runs past it is the part that is inside it. What there
    /// is nothing to play in, a start at the end of the sound or a range that has no frames in it, is heard as
    /// silence and over at once, and is not an error. A selection that is silent is the same: a part of a sound
    /// with nothing in it is a part, and not a sound that cannot be played, as a silent file would be.
    ///
    /// The samples are copied as they are played and are not kept. Anything in them that is not a number is
    /// played as nothing, since the limiter carries what it has seen from one sample to the next, and an alert
    /// is limited by what the preview left in it.
    ///
    /// - Returns: the output as it is now, for the window to say when the Mac is muted.
    @discardableResult
    public func testBuffer(_ samples: SampleBuffer, gainDB: Double, from frame: Int = 0,
                           loop range: Range<Int>? = nil) throws -> OutputState {
        guard !isPlayingAlert else { throw Failure.alertPlaying }

        let count = samples.frameCount
        func held(_ position: Int) -> Int { min(max(position, 0), count) }

        var timeline = PreviewTimeline(start: held(frame), end: held(frame), loopStart: nil)
        var once: Range<Int>?
        var round: Range<Int>?
        if let range {
            let loop = held(range.lowerBound)..<held(range.upperBound)
            if loop.isEmpty {
                timeline = PreviewTimeline(start: loop.lowerBound, end: loop.lowerBound, loopStart: nil)
            } else {
                let start = loop.contains(frame) ? frame : loop.lowerBound
                timeline = PreviewTimeline(start: start, end: loop.upperBound, loopStart: loop.lowerBound)
                round = loop
                if start != loop.lowerBound { once = start..<loop.upperBound }
            }
        } else if held(frame) < count {
            once = held(frame)..<count
            timeline = PreviewTimeline(start: held(frame), end: count, loopStart: nil)
        }

        // Made before the graph is claimed, as a sound is resolved first: a preview that cannot be made throws
        // without cutting off whatever was playing.
        let head = try once.map { try Self.previewBuffer(samples, frames: $0) }
        let body = try round.map { try Self.previewBuffer(samples, frames: $0) }
        let silence = (head == nil && body == nil) ? try Self.previewBuffer(samples, frames: 0..<0) : nil

        let play = try beginAlert(parts: 1, isAlert: false)
        eq.globalGain = Self.previewGain(gainDB)
        preview = Preview(generation: play, timeline: timeline)
        if let body {
            // The part before the loop is heard once, and the loop is queued behind it.
            if let head { player.scheduleBuffer(head, at: nil, options: .interrupts, completionHandler: nil) }
            player.scheduleBuffer(body, at: nil, options: head == nil ? [.loops, .interrupts] : .loops, completionHandler: nil)
        } else if let buffer = head ?? silence {
            player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionCallbackType: completion) { [weak self] _ in
                DispatchQueue.main.async { self?.finished(play) }
            }
        }
        player.play()
        return readOutput()
    }

    /// Stops a preview and nothing else. While an alert plays nothing is a preview, since an alert's start
    /// ends one, so it does nothing; a test sound or speech that is not a preview is left to finish. The engine
    /// is stopped, as it is when any play ends.
    public func stopTest() {
        guard isPreviewing else { return }
        preview = nil
        generation += 1
        partsPlaying = 0
        player.stop()
        engine.stop()
    }

    /// Whether a preview is playing. A loop is until it is stopped.
    public var isPreviewing: Bool {
        guard let preview else { return false }
        return preview.generation == generation
    }

    /// The frame of the sound the preview has reached, or nil when none is playing. Read from the player
    /// node's own clock when it is asked, so nothing is called back at the rate a playhead is drawn, and a
    /// window that reads it for each frame it draws pays for two reads of the clock. Before the clock has
    /// started it is the frame the preview began at. It is the frame being rendered, which is the one being
    /// heard a few milliseconds later, as the output takes it.
    public var previewFrame: Int? {
        guard let preview, preview.generation == generation else { return nil }
        // The clock is asked only once it has a time to give: asked before, the framework raises an exception.
        guard let rendered = player.lastRenderTime, rendered.isSampleTimeValid,
              let time = player.playerTime(forNodeTime: rendered), time.isSampleTimeValid else {
            return preview.timeline.start
        }
        return preview.timeline.frame(afterPlaying: Int(time.sampleTime))
    }

    /// Where a preview is, in frames of the sound it was given, from how long it has played: from its start to
    /// the end of what is played once, and then round and round a loop.
    struct PreviewTimeline: Equatable {
        /// Where it began.
        let start: Int
        /// Where it stops, or, in a loop, where the loop ends.
        let end: Int
        /// Where a loop begins again, or nil when there is none.
        let loopStart: Int?

        func frame(afterPlaying played: Int) -> Int {
            let played = max(played, 0)
            guard let loopStart else { return min(start + played, end) }
            let first = end - start
            guard played >= first else { return start + played }
            return loopStart + (played - first) % (end - loopStart)
        }
    }

    private struct Preview {
        let generation: Int
        let timeline: PreviewTimeline
    }

    private var preview: Preview?

    /// `frames` of the sound, copied into the player's format. A sound with fewer channels than the graph has
    /// plays in all of them, and one with more is played by its first two.
    private static func previewBuffer(_ samples: SampleBuffer, frames: Range<Int>) throws -> AVAudioPCMBuffer {
        // An empty range is the one frame of silence a preview of nothing ends with.
        let count = max(frames.count, 1)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let channels = buffer.floatChannelData else {
            throw Failure.engineFailed("no buffer for the preview")
        }
        buffer.frameLength = AVAudioFrameCount(count)
        for channel in 0..<Int(format.channelCount) {
            let source = samples.channels[min(channel, samples.channelCount - 1)]
            for i in 0..<count {
                let sample = frames.isEmpty ? 0 : source[frames.lowerBound + i]
                channels[channel][i] = sample.isFinite ? sample : 0
            }
        }
        return buffer
    }

    /// The graph's gain control runs from -96 to +24 dB.
    private static func previewGain(_ gainDB: Double) -> Float {
        guard !gainDB.isNaN else { return -96 }
        return Float(min(max(gainDB, -96), 24))
    }

    private func start(_ name: String, ruleGainDB: Double, isAlert: Bool) throws -> Report {
        // Resolved before the graph is claimed: a sound that cannot play
        // throws without cutting off whatever was playing.
        let sound = try resolve(name, ruleGainDB: ruleGainDB)
        let thisPlay = try beginAlert(parts: 1, isAlert: isAlert)
        return schedule(sound, for: thisPlay)
    }

    /// A sound, loaded and level-matched, ready to schedule.
    struct ResolvedSound {
        let buffer: AVAudioPCMBuffer
        let displayName: String
        let gainDB: Double
    }

    /// A sound found in the folder: its name, and either what was decoded of it before or the file, opened and not yet read.
    private enum Found {
        case decoded(AVAudioPCMBuffer, peak: Float)
        case opened(AVAudioFile, URL)
    }

    func resolve(_ name: String, ruleGainDB: Double) throws -> ResolvedSound {
        // The sound is looked up, and its file opened, while nothing is renaming in the folder. A save that
        // replaces a sound sets it aside and gives the new one its name, and between those two renames nothing
        // has the name: an alert that looked then would find no sound. What it waits for is the renames and the
        // unlinks of the sounds a replace set aside, which are all anything else holds this for, with the look at
        // the folder and the sweep's moving a sidecar aside (`SoundInstall.whileTheFolderIsUntouched`). The file is opened
        // inside, so that it is not renamed away between the lookup and the open, and is read outside: an open
        // file is not lost when its name is taken, and a long sound is not read while a save waits to rename.
        // A sound already decoded is not opened.
        let (displayName, found) = try SoundInstall.whileTheFolderIsUntouched { () throws -> (String, Found) in
            guard let url = library.url(for: name) else { throw Failure.soundNotFound(name) }
            let displayName = url.deletingPathExtension().lastPathComponent
            if let cached = cache[url] { return (displayName, .decoded(cached.buffer, peak: cached.peak)) }
            return (displayName, .opened(try open(url, as: displayName), url))
        }
        let buffer: AVAudioPCMBuffer
        let peak: Float
        switch found {
        case .decoded(let decoded, let measured):
            (buffer, peak) = (decoded, measured)
        case .opened(let file, let url):
            (buffer, peak) = try load(file, from: url, as: displayName)
        }
        guard let gain = Loudness.appliedGainDB(forPeak: peak, ruleGainDB: ruleGainDB) else {
            throw Failure.silent(displayName)
        }
        return ResolvedSound(buffer: buffer, displayName: displayName, gainDB: gain)
    }

    /// Claims the graph for a new alert: stops whatever either node was
    /// playing, starts the engine, and returns the generation every part of
    /// this alert is scheduled under. Called once per alert however many parts
    /// it has. A sound and its speech each claiming the graph would each stop
    /// everything, and the second would cut off the first.
    ///
    /// - Parameter parts: how many parts must finish before the alert is over.
    func beginAlert(parts: Int, isAlert: Bool) throws -> Int {
        player.stop()
        speechPlayer.stop()
        stopSpeakerIfOccupied()
        if !engine.isRunning {
            do { try engine.start() } catch { throw Failure.engineFailed(error.localizedDescription) }
        }
        generation += 1
        partsPlaying = parts
        // Whatever was playing has just been cut off, so this is now the
        // whole truth about what is playing.
        isPlayingAlert = isAlert
        return generation
    }

    /// Schedules a resolved sound as a part of the alert `play`.
    @discardableResult
    func schedule(_ sound: ResolvedSound, for play: Int) -> Report {
        eq.globalGain = Float(sound.gainDB)
        player.scheduleBuffer(sound.buffer, at: nil, options: .interrupts, completionCallbackType: completion) { [weak self] _ in
            DispatchQueue.main.async { self?.finished(play) }
        }
        // Unconditional: a no-op when already playing, and never skipped on
        // the word of an `isPlaying` a device change may have left stale.
        player.play()
        return Report(sound: sound.displayName, appliedGainDB: sound.gainDB, output: readOutput())
    }

    // MARK: - Speech, as a part of an alert

    /// Level-matching plus the rule's gain for the speech part.
    func setSpeechGain(_ gainDB: Double) {
        speechEQ.globalGain = Float(gainDB)
    }

    /// Schedules one rendered buffer of speech for the alert `play`, in
    /// `speechFormat`. Dropped if that alert has been interrupted since:
    /// buffers go on arriving after an utterance is cut off, and must not play
    /// under the alert that cut it off.
    func scheduleSpeech(_ buffer: AVAudioPCMBuffer, for play: Int) {
        guard play == generation else { return }
        speechPlayer.scheduleBuffer(buffer)
        speechPlayer.play()
    }

    /// The end of the speech for `play`. Its part finishes once everything
    /// scheduled before this has been heard: the synthesizer's last callback
    /// carries no audio to hang a completion on, so a single silent frame does.
    func endSpeech(for play: Int) {
        guard play == generation else { return }
        lastSpeechEnded = play
        let marker = AVAudioPCMBuffer(pcmFormat: Self.speechFormat, frameCapacity: 1)!
        marker.frameLength = 1
        marker.floatChannelData![0][0] = 0
        speechPlayer.scheduleBuffer(marker, at: nil, options: [], completionCallbackType: completion) { [weak self] _ in
            DispatchQueue.main.async { self?.finished(play) }
        }
        speechPlayer.play()
    }

    /// Plays a rule's sound and describes the result as the Inspector records
    /// it. Never throws: at an incident a failure is recorded, not raised.
    ///
    /// The row keeps the rule's gain as written — the number the user chose —
    /// not the level-matching applied beneath it.
    public func outcome(ofPlaying name: String, ruleGainDB: Double) -> AlertOutcome {
        do {
            let report = try play(sound: name, ruleGainDB: ruleGainDB)
            return .played(sound: report.sound, gainDB: ruleGainDB, outputSilent: report.output.isEffectivelySilent)
        } catch {
            return .failed(String(describing: error))
        }
    }

    /// Only the most recent alert's completions count; an interrupted one's
    /// arrive after its replacement has started, and must neither stop the
    /// engine under it nor declare the alert over. An alert with a sound and
    /// speech is over only when both have finished.
    func finished(_ play: Int) {
        guard play == generation else { return }
        partsPlaying -= 1
        guard partsPlaying <= 0 else { return }
        isPlayingAlert = false
        preview = nil
        guard mode == .live else { return }
        player.stop()
        speechPlayer.stop()
        engine.stop()
    }

    /// Opens the file through `SoundDecoding`, which the sound editor opens sounds through too, and says what is
    /// the matter in this player's own words.
    private func open(_ url: URL, as name: String) throws -> AVAudioFile {
        do {
            return try SoundDecoding.open(url)
        } catch SoundDecoding.Failure.unreadable(let reason) {
            throw Failure.unreadable(sound: name, reason: reason)
        } catch {
            throw Failure.unreadable(sound: name, reason: error.localizedDescription)
        }
    }

    /// Decodes and converts the opened file through `SoundDecoding`, which the sound editor reads sounds
    /// through too, and says what is the matter in this player's own words. The file may have lost its name since it
    /// was opened, to a sound that replaced it, and what is kept is the sound that was opened: the main actor, which
    /// is where a save makes the player forget what it decoded, cannot do so until this has returned, so what is kept
    /// of an old sound is dropped as soon as the save is told of.
    private func load(_ file: AVAudioFile, from url: URL, as name: String) throws -> (buffer: AVAudioPCMBuffer, peak: Float) {
        do {
            let converted = try decode(file)
            let loaded = (converted, Self.peak(of: converted))
            cache[url] = loaded
            return loaded
        } catch SoundDecoding.Failure.tooLong {
            throw Failure.tooLong(name)
        } catch SoundDecoding.Failure.unreadable(let reason) {
            throw Failure.unreadable(sound: name, reason: reason)
        } catch {
            throw Failure.unreadable(sound: name, reason: error.localizedDescription)
        }
    }

    static func peak(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channels = buffer.floatChannelData else { return 0 }
        var peak: Float = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            let samples = channels[channel]
            for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(samples[i])) }
        }
        return peak
    }

    // MARK: - Speaking

    /// Measures `voiceIdentifier`'s level with one silent render, once, and in
    /// doing so starts the speech service and warms the synthesizer. Called
    /// in the background when rules load, and when the editor's voice picker
    /// chooses a voice. Nothing waits on it: an alert for a voice not yet
    /// measured speaks at once, at the default level.
    public func prepareSpeech(voiceIdentifier id: String) async throws {
        let voice = try findVoice(id)
        if speechPeaks[id] != nil { return }
        if let running = calibrations[id] {
            try await running.value
            return
        }
        let calibration = Task { @MainActor in
            speechPeaks[id] = try await measure(voice)
            warmSpeaker(with: voice)
        }
        calibrations[id] = calibration
        defer { calibrations[id] = nil }
        try await calibration.value
    }

    /// Speaks `text` as a real alert: it cuts off whatever was playing, and
    /// nothing cuts it off but another alert. Returns as soon as speech is
    /// asked for; the audio follows as it renders.
    @discardableResult
    public func speak(_ text: String, voiceIdentifier: String, rate: Float, pitchMultiplier: Float,
                      ruleGainDB: Double) throws -> SpeechReport {
        try startSpeaking(text, voiceIdentifier: voiceIdentifier, rate: rate, pitchMultiplier: pitchMultiplier,
                          ruleGainDB: ruleGainDB, isAlert: true)
    }

    /// Speaks `text` so the user can judge it, through the same graph and
    /// level-matching as an alert. Refused while a real alert plays.
    @discardableResult
    public func testSpeech(_ text: String, voiceIdentifier: String, rate: Float, pitchMultiplier: Float,
                           ruleGainDB: Double) throws -> SpeechReport {
        guard !isPlayingAlert else { throw Failure.alertPlaying }
        return try startSpeaking(text, voiceIdentifier: voiceIdentifier, rate: rate, pitchMultiplier: pitchMultiplier,
                                 ruleGainDB: ruleGainDB, isAlert: false)
    }

    private func startSpeaking(_ text: String, voiceIdentifier: String, rate: Float, pitchMultiplier: Float,
                               ruleGainDB: Double, isAlert: Bool) throws -> SpeechReport {
        // Found before the graph is claimed, as a sound is resolved first: a
        // voice that cannot speak throws without cutting off whatever was playing.
        let voice = try findVoice(voiceIdentifier)
        let play = try beginAlert(parts: 1, isAlert: isAlert)
        return startSpeech(text, voice: voice, rate: rate, pitchMultiplier: pitchMultiplier,
                           ruleGainDB: ruleGainDB, for: play)
    }

    /// A sound, then speech, as one alert: the graph is claimed once, the
    /// sound is scheduled before speech is asked for, and each part is
    /// attempted whether or not the other could be.
    public func playAndSpeak(sound name: String, soundGainDB: Double, text: String, voiceIdentifier: String,
                             rate: Float, pitchMultiplier: Float, speechGainDB: Double) -> CombinedReport {
        let sound = Result { try resolve(name, ruleGainDB: soundGainDB) }.mapError(Self.failure)
        let voice = Result { try findVoice(voiceIdentifier) }.mapError(Self.failure)
        if case .failure(let soundFailure) = sound, case .failure(let voiceFailure) = voice {
            return CombinedReport(sound: .failure(soundFailure), speech: .failure(voiceFailure))
        }
        var parts = 0
        if case .success = sound { parts += 1 }
        if case .success = voice { parts += 1 }
        let play: Int
        do {
            play = try beginAlert(parts: parts, isAlert: true)
        } catch {
            let failure = Self.failure(error)
            return CombinedReport(sound: .failure(failure), speech: .failure(failure))
        }
        let soundReport = sound.map { schedule($0, for: play) }
        let speechReport = voice.map {
            startSpeech(text, voice: $0, rate: rate, pitchMultiplier: pitchMultiplier, ruleGainDB: speechGainDB, for: play)
        }
        return CombinedReport(sound: soundReport, speech: speechReport)
    }

    /// Speaks a rule's line and describes the result as the Inspector records
    /// it. Never throws: at an incident a failure is recorded, not raised.
    public func outcome(ofSpeaking text: String, speech: SpeechAction) -> AlertOutcome {
        do {
            let report = try speak(text, voiceIdentifier: speech.voiceIdentifier, rate: speech.rate,
                                   pitchMultiplier: speech.pitchMultiplier, ruleGainDB: speech.gainDB)
            return .spoke(text: text, voice: report.voiceName, gainDB: speech.gainDB,
                          outputSilent: report.output.isEffectivelySilent)
        } catch {
            return .couldNotSpeak(String(describing: error))
        }
    }

    /// A rule's sound and then its line, as one alert, described part by part.
    public func outcome(ofPlaying name: String, ruleGainDB: Double, thenSpeaking text: String,
                        speech: SpeechAction) -> AlertOutcome {
        let report = playAndSpeak(sound: name, soundGainDB: ruleGainDB, text: text,
                                  voiceIdentifier: speech.voiceIdentifier, rate: speech.rate,
                                  pitchMultiplier: speech.pitchMultiplier, speechGainDB: speech.gainDB)
        switch (report.sound, report.speech) {
        case (.success(let sound), .success(let spoken)):
            return .playedAndSpoke(sound: sound.sound, soundGainDB: ruleGainDB, text: text, voice: spoken.voiceName,
                                   speechGainDB: speech.gainDB, outputSilent: sound.output.isEffectivelySilent)
        case (.success(let sound), .failure(let failure)):
            return .playedButNotSpoken(sound: sound.sound, gainDB: ruleGainDB, reason: failure.description,
                                       outputSilent: sound.output.isEffectivelySilent)
        case (.failure(let failure), .success(let spoken)):
            return .spokeButNotPlayed(text: text, voice: spoken.voiceName, gainDB: speech.gainDB,
                                      reason: failure.description, outputSilent: spoken.output.isEffectivelySilent)
        case (.failure(let soundFailure), .failure(let speechFailure)):
            return .failed("\(soundFailure), and could not speak: \(speechFailure)")
        }
    }

    /// The installed voice with this identifier, or nil. "Installed" means
    /// listed by `speechVoices()`, the same test the rules loader uses.
    /// `AVSpeechSynthesisVoice(identifier:)` cannot be trusted for this: on the
    /// macOS 15 CI runner (2026-09-29) it returned a fallback voice (Samantha)
    /// for an identifier that is not installed rather than nil, so a misspelt
    /// voice would speak in someone else's voice instead of being reported.
    static func installedVoice(_ id: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices().first { $0.identifier == id }
    }

    /// `installedVoice`'s answer, from the list this player keeps. A voice not
    /// in the list is looked for once more in a new one before it is called
    /// missing.
    ///
    /// A voice that is in the list is confirmed by its identifier first, which
    /// took 27 to 110 µs on macOS 27.2 (2026-10-16), against 45 ms to list them
    /// all. For an identifier that is not installed that lookup answered nil
    /// there, and another voice (Samantha) on the macOS 15 runner, so only a
    /// voice with the same identifier counts. Without it, a voice removed with
    /// no notification and no reload stayed in the list, and an alert in it
    /// could speak in another voice, or not at all with no failure recorded,
    /// where it had played the fallback sound and said so.
    private func listedVoice(_ id: String) -> AVSpeechSynthesisVoice? {
        if let voice = listedVoices?.first(where: { $0.identifier == id }),
           AVSpeechSynthesisVoice(identifier: id)?.identifier == id {
            return voice
        }
        let voices = AVSpeechSynthesisVoice.speechVoices()
        listedVoices = voices
        return voices.first { $0.identifier == id }
    }

    private func findVoice(_ id: String) throws -> AVSpeechSynthesisVoice {
        guard let voice = listedVoice(id) else { throw Failure.voiceNotFound(id) }
        if unplayableVoices.contains(id) { throw Failure.voiceUnplayable(id) }
        return voice
    }

    private static func failure(_ error: Error) -> Failure {
        error as? Failure ?? .engineFailed(String(describing: error))
    }

    private func speakerSynthesizer() -> AVSpeechSynthesizer {
        if let speaker { return speaker }
        let made = AVSpeechSynthesizer()
        made.delegate = Self.speechEnd
        speaker = made
        return made
    }

    private func calibratorSynthesizer() -> AVSpeechSynthesizer {
        if let calibrator { return calibrator }
        let made = AVSpeechSynthesizer()
        made.delegate = Self.speechEnd
        calibrator = made
        return made
    }

    /// Stops the calibrator, as a measurement that did not finish in time does, and counts the stop: no measurement
    /// written before it is believed.
    func stopCalibrator() {
        calibratorStops += 1
        calibrator?.stopSpeaking(at: .immediate)
    }

    /// Takes the speaker for a new utterance and returns its token.
    private func occupySpeaker() -> Int {
        lastOccupant += 1
        speakerOccupant = lastOccupant
        return lastOccupant
    }

    private func stopSpeakerIfOccupied() {
        guard speakerOccupant != 0 else { return }
        speaker?.stopSpeaking(at: .immediate)
        speakerOccupant = 0
    }

    /// A first utterance through the speaker with this voice, silent and
    /// discarded, so an alert's first line is not also the speaker's first.
    /// Only when the speaker is free, and any alert cuts it off.
    private func warmSpeaker(with voice: AVSpeechSynthesisVoice) {
        guard speakerOccupant == 0 else { return }
        let synthesizer = speakerSynthesizer()
        let occupant = occupySpeaker()
        let utterance = AVSpeechUtterance(string: Self.calibrationPhrase)
        utterance.voice = voice
        // The speaker is free again at the end of the utterance, which a synthesizer tells in one of two ways (see
        // `renderWord`): a last empty buffer, or its delegate's word. Either frees it, and freeing it twice is nothing.
        let finish = { [weak self] in
            guard let self, self.speakerOccupant == occupant else { return }
            self.speakerOccupant = 0
        }
        Self.speechEnd.wait(for: utterance, finish)
        synthesizer.write(utterance) { buffer in
            Self.onMain {
                guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength == 0 else { return }
                finish()
            }
        }
    }

    /// Asks for speech and schedules its buffers as they arrive, under
    /// `play`. Buffers for an alert that has since been interrupted are
    /// dropped by `scheduleSpeech`, whatever the synthesizer does after being
    /// told to stop — that is unmeasured, so nothing relies on it.
    private func startSpeech(_ text: String, voice: AVSpeechSynthesisVoice, rate: Float, pitchMultiplier: Float,
                             ruleGainDB: Double, for play: Int) -> SpeechReport {
        let synthesizer = speakerSynthesizer()
        let measured = speechPeaks[voice.identifier]
        // Unmeasured, it plays as if it peaked at full scale, so it is never
        // louder than measured and can be quieter by as much as the voice's
        // peak is below full scale. The 184 installed voices peak from -13.1 to
        // -0.7 dBFS on the calibration phrase, so that is up to 13 dB.
        let gain = Loudness.appliedGainDB(forPeak: measured ?? 1, ruleGainDB: ruleGainDB) ?? ruleGainDB
        setSpeechGain(gain)
        let occupant = occupySpeaker()

        let line = {
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = voice
            utterance.rate = rate
            utterance.pitchMultiplier = pitchMultiplier
            return utterance
        }
        // The utterance the line is being spoken as: the second, if it had
        // to be written again.
        var written = line()
        let converter = SpeechConverter()
        let started = DispatchTime.now().uptimeNanoseconds
        let firstBuffer = Flag()
        let scheduledAudio = Flag()
        // Ended once, whichever comes first: the synthesizer's last empty
        // buffer, its delegate's word that the utterance is over, or the
        // watchdog. Ended twice, a sound-and-speech alert would be declared
        // over while its sound was still playing.
        let ended = Flag()
        // The end of the line as the synthesizer tells it, which is not the
        // same on every macOS (see `renderWord`): macOS 15 sends a last empty
        // buffer, and macOS 27.3 sends none and tells only its delegate.
        let finish = { [weak self] in
            guard let self, ended.set() else { return }
            if let tail = converter.flush() { self.scheduleSpeech(tail, for: play) }
            if self.speakerOccupant == occupant { self.speakerOccupant = 0 }
            // "Spoke" was reported when speech was asked for; a line
            // that produced nothing playable must at least leave a
            // trace. No words, as ever.
            if scheduledAudio.set() { Self.speechLog.notice("spoken line produced no playable audio") }
            self.endSpeech(for: play)
        }
        // A stop can land on the line written straight after it, not on the
        // utterance it was meant for (macOS 27.3, measured 2026-12-11: 14 of
        // 40 lines written at once after a stop of an utterance under about
        // 20 ms old). Such a line gets one buffer of one frame and the
        // delegate's word that it is over, and nothing more, so the alert
        // would be silent. A line the delegate ends on with less audio than
        // can be heard is therefore written again, once, while it is still
        // the speaker's: written again it was whole 14 times of 14. It goes
        // by how much audio came and not by how many buffers, so a voice that
        // gave a whole line as one buffer would not be said twice. A line that
        // a newer alert cut off is no longer the speaker's and is left ended.
        func say(_ utterance: AVSpeechUtterance, again: Bool) {
            var heard: TimeInterval = 0
            Self.speechEnd.wait(for: utterance) { [weak self] in
                guard !again, heard < Self.tooShortToHear, !ended.isSet, let self, self.speakerOccupant == occupant else {
                    finish()
                    return
                }
                self.linesWrittenAgain += 1
                Self.speechLog.notice("a spoken line was ended before it was spoken; it was written again")
                written = line()
                say(written, again: true)
            }
            synthesizer.write(utterance) { [weak self] buffer in
                Self.onMain {
                    guard let self, let pcm = buffer as? AVAudioPCMBuffer else { return }
                    if pcm.frameLength == 0 {
                        finish()
                        return
                    }
                    heard += Double(pcm.frameLength) / pcm.format.sampleRate
                    // Once the part has ended — by the watchdog, the synthesizer
                    // having been told to stop — nothing more of it is heard,
                    // even while its alert's sound plays on.
                    guard !ended.isSet else { return }
                    if firstBuffer.set() {
                        let seconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9
                        self.logSpeechLatency(seconds, calibrated: measured != nil)
                    }
                    if let converted = converter.convert(pcm), converted.frameLength > 0 {
                        _ = scheduledAudio.set()
                        self.scheduleSpeech(converted, for: play)
                    }
                }
            }
        }
        say(written, again: false)
        // A synthesizer that stops calling back would otherwise leave the
        // alert unfinished — Test Sound and Test Speech refused, and the
        // engine running — until the next alert.
        DispatchQueue.main.asyncAfter(deadline: .now() + speechStallTimeout) { [weak self] in
            MainActor.assumeIsolated {
                Self.speechEnd.forget(written)
                guard let self, ended.set() else { return }
                Self.speechLog.notice("speech did not finish in time; its part of the alert was ended")
                if self.speakerOccupant == occupant { self.stopSpeakerIfOccupied() }
                self.endSpeech(for: play)
            }
        }
        if measured == nil {
            let id = voice.identifier
            Task { try? await self.prepareSpeech(voiceIdentifier: id) }
        }
        return SpeechReport(voiceName: voice.name, appliedGainDB: gain, calibrated: measured != nil, output: readOutput())
    }

    /// Renders `calibrationPhrase` silently and returns its peak. Waits on the
    /// synthesizer's callback, never by blocking or pumping the main run loop.
    ///
    /// Each buffer also goes through the converter an alert would use, so a
    /// voice whose audio cannot be played is refused here, before any alert
    /// reports having spoken with it.
    private func measure(_ voice: AVSpeechSynthesisVoice) async throws -> Float {
        let synthesizer = calibratorSynthesizer()
        calibrationRenders += 1
        let utterance = AVSpeechUtterance(string: Self.calibrationPhrase)
        utterance.voice = voice
        let id = voice.identifier
        let converter = SpeechConverter()
        return try await withCheckedThrowingContinuation { continuation in
            let done = Flag()
            var tally = CalibrationTally()
            let stops = calibratorStops
            // The end of the utterance, once: a last empty buffer or the delegate's word, whichever this macOS gives
            // (see `renderWord`). Waiting on the empty buffer alone, no voice was ever measured on macOS 27.3.
            let finish = { [weak self] in
                guard done.set() else { return }
                // A stop of the calibrator ends what was written to it, in no set way (macOS 27.3, measured
                // 2026-12-11, three queued and a stop 50 ms in: Daniel ended the first two after one buffer each and
                // spoke the third whole, Eddy cut the first and third and spoke the second whole, and none was told
                // as cancelled). So what a measurement written before a stop heard is not the voice: it is given up
                // as the one that hung is, and the voice is neither measured by it nor marked unplayable.
                if let self, self.calibratorStops != stops {
                    continuation.resume(throwing: Failure.calibrationTimedOut(id))
                    return
                }
                tally.add(flushed: converter.flush())
                if tally.isPlayable {
                    continuation.resume(returning: tally.peak)
                } else {
                    self?.unplayableVoices.insert(id)
                    continuation.resume(throwing: Failure.voiceUnplayable(id))
                }
            }
            Self.speechEnd.wait(for: utterance, finish)
            synthesizer.write(utterance) { buffer in
                Self.onMain {
                    guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                    if pcm.frameLength == 0 {
                        finish()
                    } else if !done.isSet {
                        tally.add(peak: Self.peak(of: pcm), converted: converter.convert(pcm))
                    }
                }
            }
            // A calibration must not wait for ever. Stopping the calibrator
            // also clears anything queued behind the one that hung.
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                MainActor.assumeIsolated {
                    Self.speechEnd.forget(utterance)
                    guard done.set() else { return }
                    self?.stopCalibrator()
                    continuation.resume(throwing: Failure.calibrationTimedOut(id))
                }
            }
        }
    }

    // MARK: - A word as samples

    /// Speaks `text` once with a voice, silently, and hands back what was spoken as plain samples, to be a part of a
    /// made sound (sound editor phase 2 plan, Ruling 13 and Task 8). Nothing is played: the synthesizer writes its
    /// audio here and to no output.
    ///
    /// The text is spoken and nothing else is done with it. It is not logged, here or anywhere, and it is not kept:
    /// what comes back is audio. It is spoken on a synthesizer of its own, so no alert's speech waits behind it. It is
    /// refused while an alert plays and given up if one begins, since an alert is not to share the Mac's speech
    /// service with a word no one is waiting on. A voice that has not finished in `wordStallTimeout` is stopped, and
    /// so is one that has said more than a spoken part may be.
    ///
    /// What comes back is as the voice spoke it, at 48 kHz in both channels: the trim and the level are
    /// `SoundWord.shaped`'s.
    public func renderWord(_ text: String, voiceIdentifier id: String) async -> Result<SampleBuffer, SoundWord.Failure> {
        guard !isPlayingAlert else { return .failure(.alertPlaying) }
        let voice: AVSpeechSynthesisVoice
        do {
            voice = try findVoice(id)
        } catch Failure.voiceUnplayable {
            return .failure(.voiceUnplayable)
        } catch {
            return .failure(.voiceMissing)
        }
        _ = endWordInFlight?()
        endWordInFlight = nil
        let synthesizer: AVSpeechSynthesizer
        if let wordSpeaker {
            synthesizer = wordSpeaker
        } else {
            synthesizer = AVSpeechSynthesizer()
            synthesizer.delegate = Self.wordEnd
            wordSpeaker = synthesizer
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let converter = SpeechConverter()
        let mostFrames = Int(SoundWord.Limits.mostSeconds * Self.speechFormat.sampleRate)
        let timeout = wordStallTimeout
        let spoken: Result<[Float], SoundWord.Failure> = await withCheckedContinuation { continuation in
            let done = Flag()
            // A synthesizer that has been told to stop is not written to again, and is not let go while it stops:
            // the next word is spoken on a new one, and this one is kept for ten seconds more. Measured 2026-12-11: a
            // word written to one just stopped was sometimes never spoken (macOS 27.3), and one let go just after a
            // stop crashed the process inside the speech framework (macOS 15 and 27.3, signal 11).
            // Nor is one let go just after it has spoken: the delegate's word that an utterance is over can come
            // before the framework has finished with the synthesizer, and a player may be let go as soon as its word
            // is back (a test's is; CI's macOS 26 job died there, 2026-12-11). So every end keeps it ten seconds.
            let keep = { DispatchQueue.main.asyncAfter(deadline: .now() + 10) { _ = synthesizer } }
            let stop = { [weak self] in
                synthesizer.stopSpeaking(at: .immediate)
                synthesizer.delegate = nil
                if self?.wordSpeaker === synthesizer { self?.wordSpeaker = nil }
                keep()
            }
            endWordInFlight = {
                guard done.set() else { return false }
                stop()
                continuation.resume(returning: .failure(.timedOut))
                return true
            }
            var samples: [Float] = []
            var unconverted = false
            // The end of the word, once. A synthesizer says it has finished in one of two ways, and which is not the
            // same on every macOS: a last buffer with nothing in it (macOS 15), or only its delegate's word that the
            // utterance is over (macOS 27.3, measured 2026-12-11, where no empty buffer ever comes). Either ends it.
            let finish = {
                guard done.set() else { return }
                keep()
                Self.append(converter.flush(), to: &samples)
                continuation.resume(returning: unconverted ? .failure(.voiceUnplayable) : .success(samples))
            }
            Self.wordEnd.onFinish = { finished in
                if finished === utterance { finish() }
            }
            synthesizer.write(utterance) { [weak self] buffer in
                Self.onMain {
                    guard !done.isSet, let pcm = buffer as? AVAudioPCMBuffer else { return }
                    if self?.isPlayingAlert == true {
                        _ = done.set()
                        stop()
                        continuation.resume(returning: .failure(.alertPlaying))
                        return
                    }
                    if pcm.frameLength == 0 {
                        finish()
                        return
                    }
                    guard let converted = converter.convert(pcm) else {
                        unconverted = true
                        return
                    }
                    Self.append(converted, to: &samples)
                    if samples.count > mostFrames {
                        _ = done.set()
                        stop()
                        continuation.resume(returning: .failure(.tooLong))
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                MainActor.assumeIsolated {
                    guard done.set() else { return }
                    stop()
                    continuation.resume(returning: .failure(.timedOut))
                }
            }
        }
        switch spoken {
        case .failure(let failure):
            return .failure(failure)
        case .success(let mono):
            guard !mono.isEmpty else { return .failure(.silent) }
            guard let samples = try? SoundDecoding.samples(mono: mono, in: Self.speechFormat) else {
                return .failure(.voiceUnplayable)
            }
            return .success(samples)
        }
    }

    /// The one channel of a buffer in `speechFormat`, added to what has been spoken so far.
    private static func append(_ buffer: AVAudioPCMBuffer?, to samples: inout [Float]) {
        guard let buffer, buffer.frameLength > 0, let data = buffer.floatChannelData else { return }
        samples.append(contentsOf: UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
    }

    /// What a calibration has seen of one utterance. The voice is playable when
    /// every buffer converted without error, the whole utterance with the
    /// converter's flush gave some frames, and its peak can be heard. One
    /// buffer converting to nothing is not a failure: the resampler may be
    /// priming.
    struct CalibrationTally {
        private(set) var peak: Float = 0
        private(set) var frames = 0
        private var failed = false

        mutating func add(peak buffersPeak: Float, converted: AVAudioPCMBuffer?) {
            peak = max(peak, buffersPeak)
            if let converted { frames += Int(converted.frameLength) } else { failed = true }
        }

        mutating func add(flushed: AVAudioPCMBuffer?) {
            frames += Int(flushed?.frameLength ?? 0)
        }

        var isPlayable: Bool { !failed && frames > 0 && Loudness.isAudible(peak: peak) }
    }

    /// The only record a spoken alert leaves: how long it took, never what it
    /// said. There is no parameter a sentence could be passed through.
    func logSpeechLatency(_ seconds: Double, calibrated: Bool) {
        // Notice, not info: info is kept in memory only, and this log exists
        // to be read after a night of idle.
        Self.speechLog.notice("speech began \(seconds * 1000, format: .fixed(precision: 1)) ms after it was asked for (voice \(calibrated ? "measured" : "not yet measured", privacy: .public))")
        onSpeechLatency?(seconds, calibrated)
    }

    /// The synthesizer calls back on the main thread (measured); if it ever
    /// does not, the work hops there rather than racing the main actor.
    nonisolated private static func onMain(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { work() }
        } else {
            DispatchQueue.main.async { work() }
        }
    }

    /// On the main actor and never at once, even from the main thread: behind whatever is already waiting there.
    nonisolated private static func onMainATurnLater(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async { work() }
    }

    // MARK: - Offline rendering, for tests

    /// Pulls rendered audio out of the offline graph and measures it.
    func renderOffline(seconds: Double) throws -> (peak: Float, samplesOverFullScale: Int) {
        precondition(mode == .offline, "offline rendering only")
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096)!
        var peak: Float = 0
        var over = 0
        var remaining = AVAudioFrameCount(seconds * Self.format.sampleRate)
        while remaining > 0 {
            let frames = min(4096, remaining)
            guard try engine.renderOffline(frames, to: out) == .success else { break }
            if let channels = out.floatChannelData {
                for channel in 0..<Int(out.format.channelCount) {
                    for i in 0..<Int(out.frameLength) {
                        let sample = abs(channels[channel][i])
                        peak = max(peak, sample)
                        if sample > 1.0 { over += 1 }
                    }
                }
            }
            remaining -= frames
        }
        return (peak, over)
    }
}
