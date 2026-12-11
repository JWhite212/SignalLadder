import XCTest
@testable import NotificationCore

/// What has to hold of a spoken word in the sheet, read as text, since the app target has no tests (sound editor phase 2
/// plan, Ruling 13 and Task 8): the model holds no synthesizer and has the player speak; what is typed reaches no
/// write, no log and no sentence; the player speaks it on a synthesizer of its own, refuses while an alert plays and
/// logs nothing; and a word is a part only once it has been spoken.
final class SoundWordWiringTests: XCTestCase {
    private func model() throws -> String { try code("PulseDesignerModel.swift") }
    private func view() throws -> String { try code("PulseDesignerView.swift") }
    private func player() throws -> String { try packageCode("Sources/AlertAudio/AlertPlayer.swift") }
    private func render() throws -> String {
        try body(of: "public func renderWord(_ text: String, voiceIdentifier id: String) async -> Result<SampleBuffer, SoundWord.Failure> {",
                 in: try player())
    }

    // MARK: - No synthesizer in the sheet

    func testTheSheetHoldsNoSynthesizerAndListsNoVoicesItself() throws {
        for source in [try model(), try view()] {
            XCTAssertEqual(count("AVSpeech", in: source), 0)
            XCTAssertEqual(count("import AVFoundation", in: source), 0)
        }
        let open = try body(of: "func makeSoundDesigner(for role: AlertEditing.Role, ruleGainDB: Double) -> PulseDesignerModel? {",
                            in: try code("RuleEditorModel.swift"))
        XCTAssertTrue(open.contains("let voices = availableVoices"), "the voices are the rule editor's own list")
        XCTAssertTrue(open.contains("AlertEditing.speechVoice(for: role, in: $0)"))
        XCTAssertTrue(open.contains("voices: voices, startingVoice: starting,"))
        XCTAssertTrue(open.contains("let own = rules.first { $0.id == id }.flatMap { AlertEditing.speechVoice(for: role, in: $0) }"))
        XCTAssertTrue(open.contains("let starting = voices.contains { $0.id == own } ? own ?? defaultVoice : defaultVoice"),
                      "the step's voice when it is installed, and otherwise the Mac's own")
    }

    func testTheWordIsSpokenByThePlayerOnceAndOnlyTheNewestIsTaken() throws {
        let model = try model()
        let add = try body(of: "func addWord() {", in: model)
        XCTAssertTrue(add.hasPrefix("\nguard canAddWord, case .success(let text) = SoundWord.text(typedWord),"))
        XCTAssertEqual(count("player.renderWord(text, voiceIdentifier: voice.id)", in: model), 1)
        XCTAssertLessThan(try position(of: "let number = wordTickets.request()", in: add), try position(of: "player.renderWord(", in: add))
        XCTAssertTrue(add.contains("self?.takeWord(spoken.flatMap(SoundWord.shaped), text: text, voiceName: voice.name, askedFor: number)"),
                      "the trim and the level are SoundWord's")
        XCTAssertLessThan(try position(of: "if isPlaying { stop() }", in: add), try position(of: "isSpeakingWord = true", in: add),
                          "Play is off while a word is spoken, so a preview stops first")
        let take = try body(of: "private func takeWord(_ shaped: Result<SampleBuffer, SoundWord.Failure>, text: String, voiceName: String,",
                            in: model)
        XCTAssertTrue(take.contains("guard !isClosed, wordTickets.accept(number) else { return }"))
        XCTAssertEqual(count("wordTickets.accept(", in: model), 1)
    }

    func testAWordIsAPartOnlyOnceItHasBeenSpokenAndWhatWasSpokenIsThereBeforeTheRender() throws {
        let model = try model()
        let take = try body(of: "private func takeWord(_ shaped: Result<SampleBuffer, SoundWord.Failure>, text: String, voiceName: String,",
                            in: model)
        let success = try position(of: "case .success(let samples):", in: take)
        let failure = try position(of: "case .failure(let failure):", in: take)
        let kept = try position(of: "partWords[state.parts.upcomingID] = samples", in: take)
        let added = try position(of: "editParts { $0.addWord(text, voiceName: voiceName) }", in: take)
        XCTAssertLessThan(success, kept)
        XCTAssertLessThan(kept, added, "the render that the new part asks for finds what was spoken")
        let cleared = try position(of: "if SoundWord.text(typedWord) == .success(text) { typedWord = \"\" }", in: take)
        XCTAssertTrue(success < cleared && cleared < failure, "the field is emptied when the word is a part, and only of that word")
        XCTAssertFalse(String(take[failure...]).contains("typedWord"), "a word that was not added is left in the field")
        let remove = try body(of: "func removePart(_ id: Int) {", in: model)
        XCTAssertTrue(remove.contains("partWords = partWords.filter { kept.contains($0.key) }"), "what was spoken for a part that is gone is let go")
        XCTAssertLessThan(added, failure)
        XCTAssertEqual(count("$0.addWord(", in: model), 1)
        XCTAssertFalse(String(take[failure...]).contains("partWords["))
        let render = try body(of: "private func requestRender() {", in: model)
        XCTAssertLessThan(try position(of: "let words = partWords", in: render), try position(of: "await Task.detached(", in: render))
    }

    // MARK: - The text goes nowhere

    func testWhatIsTypedReachesNoWriteNoLogAndNoSentence() throws {
        let model = try model()
        for source in [model, try view(), try packageCode("Sources/NotificationCore/SoundWord.swift"),
                       try packageCode("Sources/NotificationCore/SoundJoin.swift"),
                       try packageCode("Sources/NotificationCore/PulseDesignerState.swift")] {
            for word in ["Logger", "os_log", "NSLog", "print(", ".write(", "UserDefaults", "FileManager", "NSPasteboard", "debugPrint("] {
                XCTAssertEqual(count(word, in: source), 0, word)
            }
        }
        // What is said or shown as a message is never made from the word.
        for line in model.components(separatedBy: "\n") where line.contains("say(") || line.contains("message =") {
            XCTAssertFalse(line.contains("text") || line.contains("typedWord") || line.contains("spoken"), line)
        }
        XCTAssertTrue(model.contains("say(PulseDesignText.wordNotAdded(failure))"))
        // The field is emptied once the word is a part, and when the sheet goes away.
        XCTAssertEqual(count("typedWord = \"\"", in: model), 3, "where it starts, once it is a part, and when the sheet closes")
        XCTAssertEqual(count("typedWord =", in: model), 4, "and where it is typed")
        let closed = try body(of: "func sheetClosed() {", in: model)
        for line in ["wordTickets.cancelAll()", "isSpeakingWord = false", "partWords = [:]", "typedWord = \"\""] {
            XCTAssertTrue(closed.contains(line), line)
        }
    }

    func testThePlayerSpeaksTheWordAndDoesNothingElseWithIt() throws {
        let render = try render()
        XCTAssertEqual(count("text", in: render), 1, "the word is handed to the utterance and to nothing else")
        XCTAssertTrue(render.contains("let utterance = AVSpeechUtterance(string: text)"))
        for word in ["speechLog", "Logger", "print(", "NSLog", "description", "privacy:"] {
            XCTAssertEqual(count(word, in: render), 0, word)
        }
    }

    // MARK: - On a synthesizer of its own, and never over an alert

    func testAWordIsSpokenOnItsOwnSynthesizerAndIsRefusedWhileAnAlertPlays() throws {
        let render = try render()
        XCTAssertTrue(render.hasPrefix("\nguard !isPlayingAlert else { return .failure(.alertPlaying) }"))
        XCTAssertEqual(count("speakerSynthesizer()", in: render), 0, "not the synthesizer an alert speaks with")
        XCTAssertEqual(count("calibratorSynthesizer()", in: render), 0, "nor the one voices are measured on")
        XCTAssertTrue(render.contains("wordSpeaker = synthesizer"))
        XCTAssertTrue(render.contains("if self?.isPlayingAlert == true {"), "an alert that begins ends it")
        XCTAssertEqual(count("stop()", in: render), 4, "an alert, too long, too late, and a newer word")
        XCTAssertEqual(count("synthesizer.stopSpeaking(at: .immediate)", in: render), 1, "all four through the one stop")
        XCTAssertEqual(count("let stop = { [weak self] in", in: render), 1)
        XCTAssertTrue(render.contains("if self?.wordSpeaker === synthesizer { self?.wordSpeaker = nil }"), "a stopped synthesizer speaks no later word")
        XCTAssertTrue(render.contains("let keep = { DispatchQueue.main.asyncAfter(deadline: .now() + 10) { _ = synthesizer } }"))
        XCTAssertEqual(count("keep()", in: render), 2, "it is not let go while it stops, nor just after it has spoken")
        XCTAssertLessThan(try position(of: "endWordInFlight?()", in: render), try position(of: "let utterance = AVSpeechUtterance(", in: render),
                          "a word no one waits on is ended before the next is begun")
        XCTAssertEqual(count("continuation.resume(", in: render), 5, "each of them and the end of the word, each behind the one flag")
        // The word ends on a last empty buffer or on the delegate's word that the utterance is over, whichever a
        // macOS gives: 27.3 never sends the empty buffer.
        XCTAssertEqual(count("finish()", in: render), 2)
        XCTAssertTrue(render.contains("if finished === utterance { finish() }"))
        XCTAssertTrue(render.contains("synthesizer.delegate = Self.wordEnd"))
        XCTAssertTrue(try player().contains("private static let wordEnd = WordEnd()"), "a kept synthesizer never outlives its delegate")
        XCTAssertTrue(try player().contains("AlertPlayer.onMain { self.onFinish?(utterance) }"))
        XCTAssertEqual(count("done.set()", in: render), 5)
        XCTAssertTrue(render.contains("DispatchQueue.main.asyncAfter(deadline: .now() + timeout)"))
        for call in ["beginAlert(", "scheduleSpeech(", "occupySpeaker(", "engine.", "setSpeechGain("] {
            XCTAssertEqual(count(call, in: render), 0, "\(call): nothing is played")
        }
        XCTAssertEqual(count("renderWord(", in: try player()), 1, "the player never speaks a word of its own accord")
    }

    // MARK: - Every other utterance ends the same two ways

    /// macOS 27.3 sends no last empty buffer, so an alert's line, a measurement and the speaker's warm-up each end on
    /// the delegate's word too, through the delegate a word has and no second kind.
    func testAnAlertsLineAMeasurementAndTheWarmUpEachEndOnTheLastBufferOrTheDelegatesWord() throws {
        let player = try player()
        let alert = try body(of: "private func startSpeech(_ text: String, voice: AVSpeechSynthesisVoice, rate: Float, pitchMultiplier: Float,",
                             in: player)
        let warm = try body(of: "private func warmSpeaker(with voice: AVSpeechSynthesisVoice) {", in: player)
        let measure = try body(of: "private func measure(_ voice: AVSpeechSynthesisVoice) async throws -> Float {", in: player)
        for spoken in [warm, measure] {
            XCTAssertEqual(count("finish()", in: spoken), 1, "the empty buffer")
            XCTAssertEqual(count("Self.speechEnd.wait(for: utterance, finish)", in: spoken), 1, "and the delegate, for its own utterance")
        }
        // An alert's line: the empty buffer ends it, and so does the delegate, unless the delegate ends it on less
        // audio than can be heard while it is still the speaker's. Then a stop landed on it, and it is written
        // again, once. By how much audio, never by how many buffers: a whole line can come as one.
        let say = try body(of: "func say(_ utterance: AVSpeechUtterance, again: Bool) {", in: alert)
        XCTAssertEqual(count("finish()", in: say), 2, "the empty buffer and the delegate")
        XCTAssertTrue(say.contains("Self.speechEnd.wait(for: utterance) { [weak self] in"))
        XCTAssertTrue(say.contains("guard !again, heard < Self.tooShortToHear, !ended.isSet, let self, self.speakerOccupant == occupant else {"),
                      "once only, and never a line a newer alert cut off")
        XCTAssertEqual(count("heard += Double(pcm.frameLength) / pcm.format.sampleRate", in: say), 1)
        XCTAssertFalse(alert.contains("buffers"), "no count of buffers decides it")
        XCTAssertTrue(player.contains("static let tooShortToHear: TimeInterval = 0.005"))
        XCTAssertEqual(count("say(written, again: true)", in: say), 1)
        XCTAssertEqual(count("say(", in: alert), 3, "declared, begun, and written again")
        XCTAssertTrue(alert.contains("say(written, again: false)"))
        XCTAssertEqual(count("synthesizer.write(", in: alert), 1, "both through the one write")
        XCTAssertTrue(alert.contains("Self.speechEnd.forget(written)"), "the watchdog gives up the one being spoken")
        XCTAssertEqual(count("say(", in: try self.render()), 0, "a word is never written again: its synthesizer is not used after a stop")
        XCTAssertEqual(count("ended.set()", in: alert), 2, "the end and the watchdog, behind the one flag")
        XCTAssertEqual(count("self.endSpeech(for: play)", in: alert), 2)
        XCTAssertEqual(count("done.set()", in: measure), 2)
        XCTAssertEqual(count("continuation.resume(", in: measure), 4)
        // A measurement written before a stop of the calibrator is given up, whichever way it ends, ahead of
        // anything it heard being read: it neither measures the voice nor marks it unplayable.
        XCTAssertTrue(measure.contains("let stops = calibratorStops"))
        let believed = try XCTUnwrap(measure.range(of: "if let self, self.calibratorStops != stops {"))
        let marked = try XCTUnwrap(measure.range(of: "self?.unplayableVoices.insert(id)"))
        let read = try XCTUnwrap(measure.range(of: "tally.add(flushed: converter.flush())"))
        XCTAssertLessThan(believed.lowerBound, read.lowerBound)
        XCTAssertLessThan(believed.lowerBound, marked.lowerBound)
        XCTAssertEqual(count("continuation.resume(throwing: Failure.calibrationTimedOut(id))", in: measure), 2)
        XCTAssertEqual(count("self?.stopCalibrator()", in: measure), 1)
        XCTAssertEqual(count("stopSpeaking(at: .immediate)", in: measure), 0, "the calibrator is stopped in one place, which counts it")
        let stop = try body(of: "func stopCalibrator() {", in: player)
        XCTAssertTrue(stop.contains("calibratorStops += 1"))
        XCTAssertEqual(count("calibrator?.stopSpeaking(at: .immediate)", in: player), 1)
        XCTAssertEqual(count("Self.speechEnd.forget(utterance)", in: measure), 1, "given up, it is no longer waited on")
        XCTAssertTrue(player.contains("let finish = waits.first { $0.utterance === utterance }?.finish"), "only its own utterance ends it")
        XCTAssertTrue(player.contains("AlertPlayer.onMainATurnLater { self.end(utterance) }"),
                      "always a turn later, behind every buffer already on its way")
        let later = try body(of: "nonisolated private static func onMainATurnLater(_ work: @escaping @MainActor () -> Void) {", in: player)
        XCTAssertTrue(later.contains("DispatchQueue.main.async { work() }"))
        XCTAssertFalse(later.contains("isMainThread"))
        XCTAssertFalse(player.contains("AlertPlayer.onMain { self.end(utterance) }"))
        XCTAssertTrue(player.contains("AlertPlayer.onMain { self.forget(utterance) }"), "one that was cut off is not waited on")
        XCTAssertEqual(count("made.delegate = Self.speechEnd", in: player), 2, "the speaker and the calibrator")
        XCTAssertTrue(player.contains("private static let speechEnd = WordEnd()"), "no synthesizer outlives its delegate")
        XCTAssertEqual(count("AVSpeechSynthesizerDelegate", in: player), 1, "one kind of delegate for all three")
    }

    // MARK: - The view

    func testTheWordRowAddsOnItsButtonAndOnReturnAndReturnThereDoesNotMakeTheSound() throws {
        let view = try view()
        XCTAssertEqual(count("model.addWord()", in: view), 2, "the button, and Return in the field")
        XCTAssertTrue(view.contains(".onSubmit { if model.typedWord.isEmpty { make() } else { model.addWord() } }"),
                      "with nothing typed, Return in the word's field makes the sound, as it does in the name's")
        XCTAssertEqual(count(".disabled(!model.canAddWord)", in: view), 1)
        XCTAssertEqual(count(".focused($wordHasFocus)", in: view), 1)
        XCTAssertTrue(view.contains(".keyboardShortcut(wordHasFocus && !model.typedWord.isEmpty ? nil : .defaultAction)"))
        XCTAssertTrue(view.contains(".accessibilityLabel(PulseDesignText.wordAccessibilityLabel)"))
        XCTAssertTrue(view.contains("if model.voices.isEmpty {"))
        XCTAssertTrue(view.contains("Text(PulseDesignText.noVoices)"))
        XCTAssertTrue(view.contains("Text(PulseDesignText.wordNote)"))
        XCTAssertTrue(view.contains("Text(PulseDesignText.speakingWord)"))
    }

    func testNoPartIsAddedAndNothingPlaysOrIsMadeWhileAWordIsSpoken() throws {
        let model = try model()
        XCTAssertTrue(model.contains("isReadingAPart: readingPart != nil || isSpeakingWord)"))
        let can = try body(of: "var canAddWord: Bool {", in: model)
        XCTAssertTrue(can.contains("guard canAddPart, voices.contains(where: { $0.id == wordVoice }) else { return false }"))
        XCTAssertTrue(can.contains("if case .success = SoundWord.text(typedWord) { return true }"))
    }
}
