import XCTest
import AVFoundation
import NotificationCore
@testable import AlertAudio

/// The held synthesizer with real, installed voices. `write` renders without
/// speaking, and the player renders offline: nothing reaches a speaker.
/// Waits spin the main run loop, where the synthesizer calls back; blocking
/// it instead would deadlock.
@MainActor
final class SpeechSynthesisTests: XCTestCase {
    private let daniel = "com.apple.voice.compact.en-GB.Daniel"
    /// An Eloquence voice: it renders at 16,000 Hz, not speech's 22,050.
    private let eddy = "com.apple.eloquence.en-GB.Eddy"

    private func player() -> AlertPlayer {
        AlertPlayer(library: SoundLibrary(customDirectory: FileManager.default.temporaryDirectory
                        .appendingPathComponent("SpeechSynthesisTests-\(UUID().uuidString)")),
                    readOutput: { OutputState(muted: false, volume: 0.5) }, mode: .offline)
    }

    private func dBFS(_ amplitude: Float) -> Double { 20 * log10(Double(max(amplitude, 1e-9))) }

    private func installed(_ id: String) throws {
        // The player's own test: a lookup by identifier alone returns a
        // fallback voice for one that is not installed, and would not skip.
        try XCTSkipIf(AlertPlayer.installedVoice(id) == nil, "voice \(id) is not installed on this Mac")
    }

    private func waitUntil(_ what: String, timeout: TimeInterval = 20, _ condition: @escaping () -> Bool) {
        let met = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { condition() } }, evaluatedWith: nil)
        met.expectationDescription = what
        wait(for: [met], timeout: timeout)
    }

    /// The same, from an async test: a blocking wait there holds the main
    /// thread the synthesizer calls back on, and nothing ever arrives.
    private func waitUntil(_ what: String, timeout: TimeInterval = 20, _ condition: @escaping () -> Bool) async {
        let met = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { condition() } }, evaluatedWith: nil)
        met.expectationDescription = what
        await fulfillment(of: [met], timeout: timeout)
    }

    /// Speaks, waits until every buffer has arrived, then renders the result.
    private func spokenPeak(_ p: AlertPlayer, _ text: String, voice: String, gain: Double = 0) async throws -> Float {
        try p.speak(text, voiceIdentifier: voice, rate: 0.5, pitchMultiplier: 1, ruleGainDB: gain)
        let play = p.generation
        await waitUntil("the speech has ended") { p.lastSpeechEnded == play }
        return try p.renderOffline(seconds: 6).peak
    }

    // MARK: - Level

    func testAMeasuredVoiceSpeaksAtTheSameLevelAsASound() async throws {
        try installed(daniel)
        let p = player()
        try await p.prepareSpeech(voiceIdentifier: daniel)
        let peak = try await spokenPeak(p, "Microsoft Teams: you were mentioned in All Hands", voice: daniel)
        XCTAssertEqual(dBFS(peak), -1, accuracy: 1.5, "level-matched like a sound at gain 0")
    }

    func testAnUnmeasuredVoiceSpeaksAtOnceAndNeverLouder() throws {
        try installed(daniel)
        let p = player()
        let report = try p.speak("Microsoft Teams: you were mentioned", voiceIdentifier: daniel,
                                 rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)
        XCTAssertFalse(report.calibrated)
        let play = p.generation
        waitUntil("the speech has ended") { p.lastSpeechEnded == play }
        let peak = try p.renderOffline(seconds: 5).peak
        XCTAssertLessThanOrEqual(dBFS(peak), -0.5, "errs quiet")
        XCTAssertGreaterThan(dBFS(peak), -6, "but is still clearly heard")
    }

    func testTheRulesGainAppliesToSpeech() async throws {
        try installed(daniel)
        let p = player()
        try await p.prepareSpeech(voiceIdentifier: daniel)
        let peak = try await spokenPeak(p, "Quieter now", voice: daniel, gain: -20)
        XCTAssertEqual(dBFS(peak), -21, accuracy: 1.5)
    }

    func testAVoiceThatRendersAtAnotherRateIsConvertedAndHeard() async throws {
        try installed(eddy)
        let p = player()
        try await p.prepareSpeech(voiceIdentifier: eddy)
        let peak = try await spokenPeak(p, "Converted from sixteen kilohertz", voice: eddy)
        XCTAssertEqual(dBFS(peak), -1, accuracy: 2)
    }

    /// An Eloquence voice whose first buffer is 6 to 19 frames long (measured
    /// 2026-11-06). Calibrated once, it was marked unplayable for the rest of
    /// the session if the resampler primed on that buffer.
    func testAVoiceWhoseFirstBufferIsShortIsStillMeasured() async throws {
        let sandy = "com.apple.eloquence.fr-CA.Sandy"
        try installed(sandy)
        let p = player()
        try await p.prepareSpeech(voiceIdentifier: sandy)
        XCTAssertNotNil(p.speechPeaks[sandy])
        XCTAssertFalse(p.unplayableVoices.contains(sandy))
    }

    // MARK: - Preparing

    func testAVoiceIsMeasuredOnce() async throws {
        try installed(daniel)
        let p = player()
        try await p.prepareSpeech(voiceIdentifier: daniel)
        try await p.prepareSpeech(voiceIdentifier: daniel)
        XCTAssertEqual(p.calibrationRenders, 1)
        XCTAssertNotNil(p.speechPeaks[daniel])
    }

    func testPreparingAVoiceAlreadyBeingMeasuredWaitsForThatMeasurement() async throws {
        try installed(daniel)
        let p = player()
        async let first: Void = p.prepareSpeech(voiceIdentifier: daniel)
        async let second: Void = p.prepareSpeech(voiceIdentifier: daniel)
        _ = try await (first, second)
        XCTAssertEqual(p.calibrationRenders, 1)
    }

    func testSpeakingAnUnmeasuredVoiceStartsItsMeasurement() throws {
        try installed(daniel)
        let p = player()
        try p.speak("Hello", voiceIdentifier: daniel, rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)
        let id = daniel
        waitUntil("the voice has been measured") { p.speechPeaks[id] != nil }
    }

    func testAnUnknownVoiceIsRefusedBeforeAnythingIsClaimed() async {
        let p = player()
        let before = p.generation
        XCTAssertThrowsError(try p.speak("x", voiceIdentifier: "com.example.gone", rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)) {
            XCTAssertEqual($0 as? AlertPlayer.Failure, .voiceNotFound("com.example.gone"))
        }
        XCTAssertEqual(p.generation, before, "whatever was playing was not cut off")
        do {
            try await p.prepareSpeech(voiceIdentifier: "com.example.gone")
            XCTFail("an unknown voice cannot be prepared")
        } catch {
            XCTAssertEqual(error as? AlertPlayer.Failure, .voiceNotFound("com.example.gone"))
        }
    }

    /// The player keeps the list of voices it has made, and an unknown voice is
    /// still refused once the list holds the voices that are installed, and
    /// again after the list is dropped.
    func testAnUnknownVoiceIsRefusedFromAKeptListAndAfterItIsDropped() async throws {
        try installed(daniel)
        let p = player()
        try await p.prepareSpeech(voiceIdentifier: daniel)
        XCTAssertThrowsError(try p.speak("x", voiceIdentifier: "com.example.gone", rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)) {
            XCTAssertEqual($0 as? AlertPlayer.Failure, .voiceNotFound("com.example.gone"))
        }
        p.forgetPreparedSounds()
        XCTAssertThrowsError(try p.speak("x", voiceIdentifier: "com.example.gone", rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)) {
            XCTAssertEqual($0 as? AlertPlayer.Failure, .voiceNotFound("com.example.gone"))
        }
        try await p.prepareSpeech(voiceIdentifier: daniel)
    }

    // MARK: - An alert never waits on a calibration

    func testAnAlertIsNotHeldUpByACalibrationInProgress() async throws {
        try installed(daniel)
        try installed(eddy)
        let p = player()
        try await p.prepareSpeech(voiceIdentifier: daniel)
        var latency: Double?
        p.onSpeechLatency = { seconds, _ in latency = seconds }
        // prepareSpeech only uses the calibrator, so without this the alert's
        // line would be the speaker's first, and the test would time its cold
        // start instead: 0.29 to 0.35 s on the macOS 15 CI runner (2026-09-29),
        // against tens of milliseconds on a Mac. Warm it, then take what this
        // machine needs to start a line with nothing in the way as the baseline.
        for line in ["Warm", "Baseline"] {
            try p.speak(line, voiceIdentifier: daniel, rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)
            let play = p.generation
            await waitUntil("\"\(line)\" has ended") { p.lastSpeechEnded == play }
        }
        let baseline = try XCTUnwrap(latency, "an uncontended line reports its latency")
        latency = nil
        // Eddy's first measurement is running when the alert arrives. Sharing
        // a synthesizer, the alert's line would have waited behind it, up to
        // ~2.5 s when measured on a Mac.
        let calibrating = Task { try? await p.prepareSpeech(voiceIdentifier: eddy) }
        try p.speak("Now", voiceIdentifier: daniel, rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)
        let play = p.generation
        await waitUntil("the alert's speech has ended") { p.lastSpeechEnded == play }
        _ = await calibrating.value
        XCTAssertLessThan(latency ?? 99, baseline + 0.25, "heard at once, not after the calibration")
        XCTAssertNotNil(p.speechPeaks[eddy], "and the calibration still finished")
    }

    // MARK: - A synthesizer that stops calling back

    func testStalledSpeechEndsItsPartOnceAndOnlyOnce() async throws {
        try installed(daniel)
        let p = player()
        p.speechStallTimeout = 0.001
        _ = p.playAndSpeak(sound: "Glass", soundGainDB: 0, text: "Stalled", voiceIdentifier: daniel,
                           rate: 0.5, pitchMultiplier: 1, speechGainDB: 0)
        let play = p.generation
        await waitUntil("the watchdog ended the speech part") { p.lastSpeechEnded == play }
        // The synthesizer's own last callback still arrives afterwards. Had it
        // ended the part a second time, the alert would be over now.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertTrue(p.isPlayingAlert, "the sound has not been heard yet")
        _ = try p.renderOffline(seconds: 3)
        await waitUntil("the sound finished too") { !p.isPlayingAlert }
    }

    // MARK: - A stop that lands on the next line

    /// On macOS 27.3 a stop can land on the line written straight after it (measured 2026-12-11: about one in
    /// three, when the stopped utterance was under 20 ms old), and that line was silent. A voice's warm-up is such
    /// an utterance: it is written as the measurement ends, and the alert here cuts it off at once. Ten alerts, so
    /// that a fault of one in three does not pass by luck; where no stop goes astray, no line is written again.
    func testALineWrittenStraightAfterAStopIsStillHeard() async throws {
        try installed(daniel)
        for attempt in 1...10 {
            let p = player()
            try await p.prepareSpeech(voiceIdentifier: daniel)
            let peak = try await spokenPeak(p, "Heard after a stop", voice: daniel)
            XCTAssertEqual(dBFS(peak), -1, accuracy: 1.5, "alert \(attempt) of 10 was not heard whole")
            XCTAssertLessThanOrEqual(p.linesWrittenAgain, 1, "a line is written again once at most")
        }
    }

    /// A line that no stop came near is written once. The other test cannot tell: a line said twice peaks as one
    /// said once does. No voice is prepared, so no warm-up is cut off, and each line waits for the speaker to be
    /// free, so nothing is stopped at all. The shortest lines are here because they give the least audio (0.4 s and
    /// more on macOS 27.3), which is what a line is judged by.
    func testALineThatNoStopCameNearIsNeverWrittenAgain() async throws {
        try installed(daniel)
        try installed(eddy)
        for voice in [daniel, eddy] {
            let p = player()
            for line in ["Microsoft Teams: you were mentioned in All Hands", "A", "1", "No", "Build failed"] {
                // The voice's measurement, begun by the first line, warms the speaker when it ends: wait that out.
                // Looked at every few milliseconds, since the other wait looks once a second and there are twenty.
                let deadline = Date().addingTimeInterval(20)
                while p.speakerOccupant != 0, Date() < deadline { try await Task.sleep(nanoseconds: 5_000_000) }
                XCTAssertEqual(p.speakerOccupant, 0, "the speaker is free")
                try p.speak(line, voiceIdentifier: voice, rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)
                let play = p.generation
                while p.lastSpeechEnded != play, Date() < deadline { try await Task.sleep(nanoseconds: 5_000_000) }
                XCTAssertEqual(p.lastSpeechEnded, play, "the speech has ended")
                XCTAssertEqual(p.linesWrittenAgain, 0, "a line of \(line.count) characters was written twice")
            }
        }
    }

    // MARK: - A stop of the calibrator

    /// A measurement that hangs is given up by stopping the calibrator, and the stop also ends whatever else was
    /// written to it, after a buffer or so and with no word that it was cut off (macOS 27.3, measured 2026-12-11).
    /// Such a measurement heard next to nothing of a voice that is fine, and marked it unplayable until the app was
    /// started again. It is given up as the one that hung is, and the voice is measured the next time.
    func testAMeasurementACalibratorStopEndedMarksNoVoiceUnplayable() async throws {
        try installed(daniel)
        let p = player()
        let id = daniel
        let cut = Task { try await p.prepareSpeech(voiceIdentifier: id) }
        while p.calibrationRenders < 1 { await Task.yield() }
        p.stopCalibrator()
        do {
            try await cut.value
            XCTFail("a measurement written before a stop is not believed")
        } catch {
            XCTAssertEqual(error as? AlertPlayer.Failure, .calibrationTimedOut(id))
        }
        XCTAssertTrue(p.unplayableVoices.isEmpty, "the voice is fine")
        XCTAssertNil(p.speechPeaks[id], "and what little was heard is not its level")
        // Not at once: a stop can land on what is written straight after it (see `startSpeech`).
        try await Task.sleep(nanoseconds: 300_000_000)
        try await p.prepareSpeech(voiceIdentifier: id)
        XCTAssertNotNil(p.speechPeaks[id])
        XCTAssertEqual(p.calibratorStops, 1)
    }

    // MARK: - Test speech yields to alerts

    func testTestSpeechIsRefusedWhileAnAlertPlays() throws {
        try installed(daniel)
        let p = player()
        try p.play(sound: "Glass", ruleGainDB: 0)
        XCTAssertThrowsError(try p.testSpeech("x", voiceIdentifier: daniel, rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)) {
            XCTAssertEqual($0 as? AlertPlayer.Failure, .alertPlaying)
        }
    }

    func testAnAlertCutsOffTestSpeech() throws {
        try installed(daniel)
        let p = player()
        try p.testSpeech("A long sentence to be cut off part of the way through", voiceIdentifier: daniel,
                         rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)
        let test = p.generation
        try p.play(sound: "Glass", ruleGainDB: 0)
        XCTAssertTrue(p.isPlayingAlert)
        XCTAssertNotEqual(p.generation, test, "the test's remaining speech is disowned")
    }

    // MARK: - Sound and speech together

    func testASoundAndSpeechAlertClaimsTheGraphOnceAndPlaysBoth() throws {
        try installed(daniel)
        let p = player()
        let before = p.generation
        let report = p.playAndSpeak(sound: "Glass", soundGainDB: 0, text: "Glass, then this", voiceIdentifier: daniel,
                                    rate: 0.5, pitchMultiplier: 1, speechGainDB: 0)
        XCTAssertEqual(p.generation, before + 1)
        XCTAssertEqual(try report.sound.get().sound, "Glass")
        XCTAssertEqual(try report.speech.get().voiceName, "Daniel")
        let play = p.generation
        waitUntil("the speech has ended") { p.lastSpeechEnded == play }
        XCTAssertTrue(p.isPlayingAlert, "the sound part has not finished yet")
        XCTAssertLessThan(dBFS(try p.renderOffline(seconds: 5).peak), 0.01)
    }

    func testAMissingVoiceDoesNotSilenceTheSound() throws {
        let p = player()
        let report = p.playAndSpeak(sound: "Glass", soundGainDB: 0, text: "x", voiceIdentifier: "com.example.gone",
                                    rate: 0.5, pitchMultiplier: 1, speechGainDB: 0)
        XCTAssertEqual(try report.sound.get().sound, "Glass")
        XCTAssertEqual(report.speech, .failure(.voiceNotFound("com.example.gone")))
        XCTAssertEqual(dBFS(try p.renderOffline(seconds: 3).peak), -1, accuracy: 0.5)
    }

    func testAMissingSoundDoesNotSilenceTheSpeech() throws {
        try installed(daniel)
        let p = player()
        let report = p.playAndSpeak(sound: "Nope", soundGainDB: 0, text: "Still said", voiceIdentifier: daniel,
                                    rate: 0.5, pitchMultiplier: 1, speechGainDB: 0)
        XCTAssertEqual(report.sound, .failure(.soundNotFound("Nope")))
        XCTAssertEqual(try report.speech.get().voiceName, "Daniel")
        let play = p.generation
        waitUntil("the speech has ended") { p.lastSpeechEnded == play }
        XCTAssertGreaterThan(try p.renderOffline(seconds: 5).peak, 0.1)
    }

    func testWhenBothPartsAreMissingNothingIsClaimed() {
        let p = player()
        let before = p.generation
        let report = p.playAndSpeak(sound: "Nope", soundGainDB: 0, text: "x", voiceIdentifier: "com.example.gone",
                                    rate: 0.5, pitchMultiplier: 1, speechGainDB: 0)
        XCTAssertEqual(report.sound, .failure(.soundNotFound("Nope")))
        XCTAssertEqual(report.speech, .failure(.voiceNotFound("com.example.gone")))
        XCTAssertEqual(p.generation, before)
    }

    // MARK: - Outcomes, as the Inspector records them

    func testASpokenOutcomeNamesTheVoiceAndKeepsTheLineForTheInspector() throws {
        try installed(daniel)
        let p = player()
        let outcome = p.outcome(ofSpeaking: "Teams: hi", speech: SpeechAction(voiceIdentifier: daniel, gainDB: -3))
        XCTAssertEqual(outcome, .spoke(text: "Teams: hi", voice: "Daniel", gainDB: -3, outputSilent: false))
    }

    func testAMissingVoiceIsRecordedNotThrown() {
        let p = player()
        XCTAssertEqual(p.outcome(ofSpeaking: "x", speech: SpeechAction(voiceIdentifier: "com.example.gone")),
                       .couldNotSpeak("voice \"com.example.gone\" is not installed"))
    }

    func testACombinedOutcomeSaysWhatEachPartDid() throws {
        try installed(daniel)
        let speech = SpeechAction(voiceIdentifier: daniel)
        XCTAssertEqual(player().outcome(ofPlaying: "Glass", ruleGainDB: 6, thenSpeaking: "hi", speech: speech),
                       .playedAndSpoke(sound: "Glass", soundGainDB: 6, text: "hi", voice: "Daniel", speechGainDB: 0, outputSilent: false))
        XCTAssertEqual(player().outcome(ofPlaying: "Glass", ruleGainDB: 0, thenSpeaking: "hi",
                                        speech: SpeechAction(voiceIdentifier: "com.example.gone")),
                       .playedButNotSpoken(sound: "Glass", gainDB: 0, reason: "voice \"com.example.gone\" is not installed", outputSilent: false))
        XCTAssertEqual(player().outcome(ofPlaying: "Glas", ruleGainDB: 0, thenSpeaking: "hi", speech: speech),
                       .spokeButNotPlayed(text: "hi", voice: "Daniel", gainDB: 0, reason: "sound \"Glas\" was not found", outputSilent: false))
        XCTAssertEqual(player().outcome(ofPlaying: "Glas", ruleGainDB: 0, thenSpeaking: "hi",
                                        speech: SpeechAction(voiceIdentifier: "com.example.gone")),
                       .failed("sound \"Glas\" was not found, and could not speak: voice \"com.example.gone\" is not installed"))
    }

    // MARK: - What a spoken alert leaves behind

    func testEachSpokenAlertReportsItsLatencyAndNothingElse() throws {
        try installed(daniel)
        let p = player()
        var reported: [(Double, Bool)] = []
        p.onSpeechLatency = { reported.append(($0, $1)) }
        try p.speak("Latency only", voiceIdentifier: daniel, rate: 0.5, pitchMultiplier: 1, ruleGainDB: 0)
        let play = p.generation
        waitUntil("the speech has ended") { p.lastSpeechEnded == play }
        XCTAssertEqual(reported.count, 1)
        XCTAssertGreaterThan(reported.first?.0 ?? 0, 0)
        XCTAssertEqual(reported.first?.1, false, "this voice had not been measured yet")
    }

    // MARK: - A word spoken to be a part of a made sound (sound editor phase 2, Task 8)

    func testARealWordIsSpokenAsSamplesAndIsTrimmedAndLevelled() async throws {
        try installed(daniel)
        let p = player()
        let spoken = try await p.renderWord("database", voiceIdentifier: daniel).get()
        XCTAssertEqual(spoken.channelCount, 2)
        XCTAssertEqual(spoken.channels[0], spoken.channels[1])
        XCTAssertTrue(Loudness.isAudible(peak: spoken.peak))
        XCTAssertGreaterThan(spoken.duration, 0.2)
        XCTAssertLessThan(spoken.duration, 5)
        XCTAssertFalse(p.isPlayingAlert, "speaking a word is not an alert")
        XCTAssertEqual(p.speakerOccupant, 0, "and is not on the synthesizer an alert speaks with")

        let shaped = try SoundWord.shaped(spoken).get()
        XCTAssertEqual(shaped.peak, SoundJoin.levelledPeak, accuracy: 1e-4)
        XCTAssertLessThanOrEqual(shaped.frameCount, spoken.frameCount)
        XCTAssertGreaterThan(shaped.duration, 0.2)
        // What was spoken joins with a pattern as a sound does.
        let pattern = PulseDesign.presets[0].design.render()
        let joined = try SoundJoin.join([.audio(pattern), .audio(shaped)]).get()
        XCTAssertEqual(joined.frameCount, pattern.frameCount + shaped.frameCount)
    }

    func testAWordFromAVoiceAtAnotherRateIsBroughtToTheRateOfEverySoundWhole() async throws {
        try installed(eddy)
        let p = player()
        let spoken = try await p.renderWord("database", voiceIdentifier: eddy).get()
        XCTAssertEqual(spoken.channelCount, 2)
        XCTAssertEqual(spoken.channels[0], spoken.channels[1])
        XCTAssertTrue(Loudness.isAudible(peak: spoken.peak))
        XCTAssertGreaterThan(spoken.duration, 0.2, "at 48 kHz it is as long as it was said, and not a third of it")
        XCTAssertLessThan(spoken.duration, 5)
        XCTAssertEqual(try SoundWord.shaped(spoken).get().peak, SoundJoin.levelledPeak, accuracy: 1e-4)
    }

    func testAWordNoOneWaitsOnIsEndedWhenAnotherIsBegunAndTheNewOneIsSpoken() async throws {
        try installed(daniel)
        let p = player()
        let first = Task { await p.renderWord("the database is down again tonight", voiceIdentifier: self.daniel) }
        await Task.yield()
        let second = try await p.renderWord("down", voiceIdentifier: daniel).get()
        XCTAssertTrue(Loudness.isAudible(peak: second.peak))
        let ended = await first.value
        XCTAssertEqual(ended, .failure(.timedOut), "the first was given up for the second")
    }

    func testAVoiceThatDoesNotFinishInTimeIsGivenUpAndTheNextWordIsStillSpoken() async throws {
        try installed(daniel)
        let p = player()
        p.wordStallTimeout = 0
        let late = await p.renderWord("database", voiceIdentifier: daniel)
        XCTAssertEqual(late, .failure(.timedOut))
        p.wordStallTimeout = SoundWord.Limits.mostSeconds
        let spoken = try await p.renderWord("down", voiceIdentifier: daniel).get()
        XCTAssertTrue(Loudness.isAudible(peak: spoken.peak))
    }

    func testAWordIsGivenUpWhenAnAlertBeginsWhileItIsBeingSpoken() async throws {
        try installed(daniel)
        let p = player()
        let word = Task { await p.renderWord("the database is down again tonight", voiceIdentifier: self.daniel) }
        await Task.yield()
        try p.play(sound: "Glass", ruleGainDB: 0)
        let spoken = await word.value
        XCTAssertEqual(spoken, .failure(.alertPlaying))
        XCTAssertTrue(p.isPlayingAlert, "the alert is as it was")
    }
}
