import XCTest
@testable import NotificationCore

/// What has to hold of joining sounds in the sheet, read as text, since the app target has no tests (sound editor phase 2
/// plan, Task 7): a sound is read before it is a part, off the main actor and by the reader alone; the reader writes
/// nothing; the join is inside the one render; and a joined sound is made by the one make, which is still the one install.
final class SoundJoinWiringTests: XCTestCase {
    private func model() throws -> String { try code("PulseDesignerModel.swift") }
    private func view() throws -> String { try code("PulseDesignerView.swift") }
    private func reader() throws -> String { try packageCode("Sources/AlertAudio/SoundPartReader.swift") }

    func testASoundIsReadInADetachedTaskByTheReaderAndOnlyTheNewestReadIsTaken() throws {
        let model = try model()
        XCTAssertEqual(count("SoundPartReader(", in: model), 1)
        let add = try body(of: "func addSound(_ name: String) {", in: model)
        XCTAssertLessThan(try position(of: "let number = readTickets.request()", in: add), try position(of: "await Task.detached(", in: add))
        XCTAssertTrue(add.contains("self?.takeRead(read, of: name, askedFor: number)"))
        let take = try body(of: "private func takeRead(_ read: Result<SampleBuffer, SoundPartFailure>, of name: String, askedFor number: Int) {",
                            in: model)
        XCTAssertTrue(take.contains("guard !isClosed, readTickets.accept(number) else { return }"))
        XCTAssertEqual(count("readTickets.accept(", in: model), 1)
    }

    func testASoundIsAPartOnlyOnceItHasBeenReadAndOneThatWasNotIsSaidAndChangesNothing() throws {
        let model = try model()
        let take = try body(of: "private func takeRead(_ read: Result<SampleBuffer, SoundPartFailure>, of name: String, askedFor number: Int) {",
                            in: model)
        let success = try position(of: "case .success(let samples):", in: take)
        let failure = try position(of: "case .failure(let failure):", in: take)
        let added = try position(of: "editParts { $0.addSound(name) }", in: take)
        XCTAssertTrue(success < added && added < failure, "the part is added in the success case and in no other")
        XCTAssertLessThan(try position(of: "partSounds[name] = samples", in: take), added, "what was read is kept before the part is one")
        XCTAssertTrue(String(take[failure...]).contains("say(PulseDesignText.partNotAdded(name, failure))"))
        XCTAssertEqual(count("$0.addSound(name)", in: String(take[failure...])), 0)
        // The only other place a sound is added is for one that was read before in this sheet.
        let add = try body(of: "func addSound(_ name: String) {", in: model)
        XCTAssertTrue(add.contains("guard partSounds[name] == nil else {"))
        XCTAssertEqual(count("$0.addSound(name)", in: model), 2)
    }

    func testNoPartIsAddedWhileOneIsBeingReadOrWhenTheListIsFull() throws {
        let model = try model()
        XCTAssertTrue(model.contains("var canAddPart: Bool { state.parts.canAdd && readingPart == nil && !isSpeakingWord }"))
        XCTAssertTrue(try body(of: "func addSound(_ name: String) {", in: model).hasPrefix("\nguard canAddPart else { return }"))
        XCTAssertEqual(count(".disabled(!model.canAddPart)", in: try view()), 2, "the silence and the pattern")
        XCTAssertEqual(count(".disabled(!model.canAddSound)", in: try view()), 1, "the menu of sounds")
        XCTAssertTrue(model.contains("var canAddSound: Bool { canAddPart && !(ownSounds.isEmpty && macOSSounds.isEmpty) }"),
                      "and the menu is off while there is no sound to offer, which is also before the sounds are listed")
    }

    func testAHeadingOfTheMenuIsDrawnOnlyOverSoundsThatAreThere() throws {
        let view = try view()
        XCTAssertLessThan(try position(of: "if !offered.own.isEmpty {", in: view), try position(of: "Section(PulseDesignText.yourSounds) {", in: view))
        XCTAssertLessThan(try position(of: "if !offered.macOS.isEmpty {", in: view), try position(of: "Section(PulseDesignText.macOSSounds) {", in: view))
    }

    func testAPreviewIsStoppedBeforeASoundIsReadSinceStopIsOffWhileOneIs() throws {
        let add = try body(of: "func addSound(_ name: String) {", in: try model())
        XCTAssertLessThan(try position(of: "if isPlaying { stop() }", in: add), try position(of: "readingPart = name", in: add))
    }

    func testWhatIsSaidOfThePatternsPitchesIsSaidOnlyWhileThePatternIsAPart() throws {
        let view = try view()
        XCTAssertLessThan(try position(of: "if model.state.parts.hasPattern {\nForEach(PulseDesignText.advice(for: model.state.design)", in: view),
                          try position(of: "if model.isPlaying && model.outputIsSilent {", in: view))
    }

    func testTheJoinIsInsideTheOneRenderAndTheModelJoinsNothingItself() throws {
        let model = try model()
        XCTAssertEqual(count("SoundJoin.join(", in: model), 0)
        XCTAssertEqual(count("SoundJoin.", in: try view().replacingOccurrences(of: "SoundJoin.Limits.", with: "")), 0)
        let render = try body(of: "private func requestRender() {", in: model)
        XCTAssertTrue(render.contains("PulseDesignRendering.render(design, parts: parts, sounds: sounds, words: words, ruleGainDB: rule)"))
        XCTAssertLessThan(try position(of: "let sounds = partSounds", in: render), try position(of: "await Task.detached(", in: render),
                          "the task is handed values, and not the model")
    }

    func testPartsThatDoNotComeToASoundLeaveNothingToPlayOrMakeAndSayWhy() throws {
        let model = try model()
        let take = try body(of: "private func takeRender(_ made: PulseJoinResult, of parts: SoundJoinParts, askedFor number: Int) {", in: model)
        let failure = String(take[try position(of: "case .failure(let failure):", in: take)...])
        XCTAssertTrue(failure.contains("rendered = nil"))
        XCTAssertTrue(failure.contains("joinProblem = PulseDesignText.joinFailure(failure, parts: parts.parts)"))
        XCTAssertTrue(model.contains("hasRender: rendered != nil"))
        XCTAssertTrue(model.contains("isReadingAPart: readingPart != nil"))
        XCTAssertTrue(try body(of: "func make() async -> Bool {", in: model)
            .hasPrefix("\nguard let name = controls.nameToMake, let samples = rendered?.samples else { return false }"))
    }

    func testAJoinedSoundIsMadeByTheOneMakeWhichIsStillTheOneInstall() throws {
        let model = try model()
        XCTAssertEqual(count(".make(samples:", in: model), 1)
        XCTAssertEqual(count("SoundInstall", in: model), 0)
        let maker = try packageCode("Sources/AlertAudio/SoundMaker.swift")
        XCTAssertEqual(count(".install(", in: maker), 1, "still one call to install")
        XCTAssertEqual(count("SoundJoin", in: maker), 0, "the maker is handed samples and knows nothing of parts")
    }

    func testTheReaderOnlyReads() throws {
        let reader = try reader()
        for write in ["FileManager", "moveItem", "copyItem", "removeItem", "createDirectory", ".write(", "SoundEditStore",
                      "SoundImport(", "SoundMaker", ".install(", "replaceItem", "FileHandle(forWriting", "Logger", "os_log", "print("] {
            XCTAssertEqual(count(write, in: reader), 0, "the reader does not \(write)")
        }
        XCTAssertEqual(count("SoundInstall.whileTheFolderIsUntouched", in: reader), 1, "looked up and opened with nothing renaming")
        XCTAssertEqual(count("SoundDecoding.samples(", in: reader), 1, "decoded as the player and the editor decode")
        XCTAssertTrue(reader.contains("maximumSeconds: AlertPlayer.maximumSeconds"), "held to what an alert may be")
        let locked = try body(of: "let opened: Result<AVAudioFile, SoundPartFailure> = SoundInstall.whileTheFolderIsUntouched {", in: reader)
        XCTAssertEqual(count("SoundDecoding.samples(", in: locked), 0, "nothing is read under the lock an alert waits for")
    }

    func testWhatWasReadIsLetGoWhenTheSheetGoesAway() throws {
        let closed = try body(of: "func sheetClosed() {", in: try model())
        XCTAssertTrue(closed.contains("readTickets.cancelAll()"))
        XCTAssertTrue(closed.contains("partSounds = [:]"))
        XCTAssertTrue(closed.contains("readingPart = nil"))
    }

    func testAChangeToThePartsStopsAPreviewAndRendersAgainAndOneThatChangedNothingDoesNot() throws {
        let edit = try body(of: "private func editParts(_ change: (inout PulseDesignerState) -> Void) {", in: try model())
        XCTAssertTrue(edit.contains("guard state.parts != before else { return }"))
        XCTAssertTrue(edit.hasSuffix("changed()\n") || edit.contains("changed()"))
    }

    func testThePatternsControlsAreOffWhileThePatternIsNotAPartAndTheSheetSaysSo() throws {
        let view = try view()
        XCTAssertEqual(count(".disabled(!model.state.parts.hasPattern)", in: view), 1)
        XCTAssertTrue(view.contains("Text(PulseDesignText.patternNotAPart)"))
        XCTAssertTrue(view.contains("if !list.hasPattern {\nButton(PulseDesignText.addPattern) { model.addPattern() }")
                        || view.contains("Button(PulseDesignText.addPattern) { model.addPattern() }"))
    }

    func testEveryButtonOfAPartThatIsDrawnAsASymbolIsNamedForVoiceOverAndHasHelp() throws {
        let view = try view()
        for name in ["moveUp", "moveDown", "remove"] {
            XCTAssertEqual(count(".accessibilityLabel(PulseDesignText.\(name)(entry.part, position: place, of: count))", in: view), 1, name)
            XCTAssertEqual(count(".help(PulseDesignText.\(name)(entry.part, position: place, of: count))", in: view), 1, name)
        }
        XCTAssertTrue(view.contains("let place = list.position(of: entry.id) ?? 1"))
        XCTAssertTrue(view.contains("Stepper(PulseDesignText.silenceLengthAccessibilityLabel(position: place, of: count),"))
        XCTAssertFalse(view.contains(".accessibilityLabel(PulseDesignText.silenceLengthAccessibilityLabel"),
                       "the hidden label names it, and a second name beside it was read as well")
        XCTAssertTrue(view.contains(".accessibilityValue(PulseDesignText.silenceValue(seconds))"))
    }
}
