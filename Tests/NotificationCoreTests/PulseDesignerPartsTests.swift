import XCTest
@testable import NotificationCore

/// The parts of the sheet that makes a sound (sound editor phase 2 plan, Task 7), as the sheet's state, its render, its
/// controls and its words hold them: a sheet no part was added to is the sheet it was, a joined sound is called one,
/// what the parts come to is `SoundJoin`'s, and nothing is played or made when they come to nothing.
final class PulseDesignerPartsTests: XCTestCase {
    private typealias Text = PulseDesignText

    private func tone(frames: Int, peak: Float = 0.5) -> SampleBuffer {
        var samples = (0..<frames).map { peak * Float(sin(Double($0) * 0.3)) }
        if frames > 2 { samples[1] = peak }
        return SampleBuffer(channels: [samples, samples])!
    }

    // MARK: - The state

    func testTheSheetOpensWithThePatternAsItsOnlyPartAndThePulseName() {
        for role in [AlertEditing.Role.first, .repeating, .final] {
            let state = PulseDesignerState(role: role)
            XCTAssertTrue(state.parts.isPatternAlone, "\(role)")
            XCTAssertTrue(state.typedName.hasPrefix(Text.baseName))
        }
    }

    func testANameThatWasNotTypedFollowsWhatThePartsAre() {
        var state = PulseDesignerState(role: .repeating, ownSounds: ["Joined repeat"], macOSSounds: ["Glass"])
        XCTAssertEqual(state.typedName, "Pulse repeat")
        let glass = state.addSound("Glass")!
        XCTAssertEqual(state.typedName, "Joined repeat 2", "a joined sound is called one, with the next number that is free")
        state.removePart(glass)
        XCTAssertEqual(state.typedName, "Pulse repeat", "and the pattern alone is a pulse again")
        state.addSilence()
        XCTAssertEqual(state.typedName, "Joined repeat 2")
    }

    func testANameThatWasTypedIsNotChangedByTheParts() {
        var state = PulseDesignerState(role: .first)
        state.setTypedName("Pager")
        state.addSound("Glass")
        state.addSilence()
        XCTAssertEqual(state.typedName, "Pager")
        state.refreshSuggestion(ownSounds: ["Pager"], macOSSounds: [])
        XCTAssertEqual(state.typedName, "Pager")
    }

    func testTheSoundsThatAreTakenAreKeptForTheNextSuggestion() {
        var state = PulseDesignerState(role: .first)
        state.refreshSuggestion(ownSounds: ["Joined", "Joined 2"], macOSSounds: [])
        state.addSilence()
        XCTAssertEqual(state.typedName, "Joined 3")
    }

    func testEveryChangeToThePartsIsThePartsOwn() {
        var state = PulseDesignerState(role: .first)
        var parts = SoundJoinParts()
        let a = state.addSound("Glass")!, b = state.addSilence()!
        XCTAssertEqual(parts.addSound("Glass"), a)
        XCTAssertEqual(parts.addSilence(), b)
        state.movePartUp(b); parts.moveUp(b)
        state.movePartDown(0); parts.moveDown(0)
        state.setSilenceSeconds(2, for: b); parts.setSilenceSeconds(2, for: b)
        state.removePart(a); parts.remove(a)
        XCTAssertNil(state.addPattern()); XCTAssertNil(parts.addPattern())
        XCTAssertEqual(state.parts, parts)
        XCTAssertEqual(state.parts.parts, [.silence(seconds: 2), .pattern])
    }

    func testAChangeToThePartsLeavesThePatternAsItWas() {
        var state = PulseDesignerState(role: .final)
        let design = state.design, asked = state.askedCount
        state.addSound("Glass")
        state.removePart(0)
        XCTAssertEqual(state.design, design)
        XCTAssertEqual(state.askedCount, asked)
    }

    // MARK: - The render

    func testThePatternAloneRendersAsItAlwaysDid() throws {
        for preset in PulseDesign.presets {
            let joined = try PulseDesignRendering.render(preset.design, parts: SoundJoinParts(), sounds: [:], ruleGainDB: 3).get()
            XCTAssertEqual(joined, PulseDesignRendering.render(preset.design, ruleGainDB: 3), preset.id)
        }
    }

    func testThePartsAreJoinedInOrderAndWhatIsSaidAndPlayedIsOfTheWhole() throws {
        var parts = SoundJoinParts()
        parts.addSilence()
        parts.addSound("Glass")
        let glass = tone(frames: 9600, peak: 0.3)
        let design = PulseDesign.steadyBeeps
        let rendered = try PulseDesignRendering.render(design, parts: parts, sounds: ["Glass": glass], ruleGainDB: 6).get()
        let pieces = try parts.pieces(pattern: design.render(), sounds: ["Glass": glass]).get()
        let whole = try SoundJoin.join(pieces).get()
        XCTAssertEqual(rendered.samples, whole)
        XCTAssertEqual(rendered.samples.frameCount, design.frameCount + SampleBuffer.frames(seconds: 0.25) + 9600)
        XCTAssertEqual(rendered.findings, SoundChecks.findings(in: whole))
        XCTAssertEqual(rendered.previewGainDB, Loudness.appliedGainDB(forPeak: whole.peak, ruleGainDB: 6))
    }

    func testWithoutThePatternTheSoundsAloneAreJoined() throws {
        var parts = SoundJoinParts()
        parts.remove(0)
        parts.addSound("A")
        parts.addSound("B")
        let a = tone(frames: 4800), b = tone(frames: 2400)
        let rendered = try PulseDesignRendering.render(.steadyBeeps, parts: parts, sounds: ["A": a, "B": b], ruleGainDB: 0).get()
        XCTAssertEqual(rendered.samples.frameCount, 7200, "the pattern is no part of it")
    }

    func testWhatTheJoinRefusesAndASoundThatWasNotReadAreSaidAsFailures() {
        var none = SoundJoinParts()
        none.remove(0)
        XCTAssertEqual(PulseDesignRendering.render(.steadyBeeps, parts: none, sounds: [:], ruleGainDB: 0), .failure(.join(.noParts)))
        var quiet = none
        quiet.addSilence()
        XCTAssertEqual(PulseDesignRendering.render(.steadyBeeps, parts: quiet, sounds: [:], ruleGainDB: 0), .failure(.join(.onlySilence)))
        var missing = SoundJoinParts()
        missing.addSound("Gone")
        XCTAssertEqual(PulseDesignRendering.render(.steadyBeeps, parts: missing, sounds: [:], ruleGainDB: 0), .failure(.notRead(name: "Gone")))
        var long = SoundJoinParts()
        long.addSound("Long")
        let thirty = tone(frames: SoundJoin.Limits.longestFrames)
        XCTAssertEqual(PulseDesignRendering.render(.steadyBeeps, parts: long, sounds: ["Long": thirty], ruleGainDB: 0),
                       .failure(.join(.tooLong(frames: SoundJoin.Limits.longestFrames + PulseDesign.steadyBeeps.frameCount))))
    }

    // MARK: - The controls

    private func controls(hasRender: Bool = true, isReadingAPart: Bool = false) -> PulseDesignControls {
        PulseDesignControls(isRendering: false, verdict: .free("Joined"), isMaking: false, findings: [],
                            hasRender: hasRender, isReadingAPart: isReadingAPart)
    }

    func testWithASoundToMakePlayAndMakeAreOnAsTheyWere() {
        XCTAssertTrue(controls().canPlay)
        XCTAssertTrue(controls().canMake)
        XCTAssertEqual(controls().nameToMake, "Joined")
        let asBefore = PulseDesignControls(isRendering: false, verdict: .free("Pulse"), isMaking: false, findings: [])
        XCTAssertTrue(asBefore.canPlay && asBefore.canMake, "a sheet that says nothing of parts is as it was")
    }

    func testWhenThePartsCameToNothingNothingIsPlayedOrMade() {
        let none = controls(hasRender: false)
        XCTAssertFalse(none.canPlay)
        XCTAssertFalse(none.canMake)
        XCTAssertNil(none.nameToMake)
    }

    func testWhileASoundIsBeingReadToBeAPartNothingIsPlayedOrMade() {
        let reading = controls(isReadingAPart: true)
        XCTAssertFalse(reading.canPlay)
        XCTAssertFalse(reading.canMake)
        XCTAssertNil(reading.nameToMake)
    }

    // MARK: - The sounds that are offered

    func testTheSoundsOfferedAreTheUsersOwnAndMacOSsWithoutThoseTheUsersHide() {
        let offered = SoundJoinParts.offeredSounds(own: ["pager", "Alarm", "glass"], macOS: ["Glass", "Basso", "Sosumi"])
        XCTAssertEqual(offered.own, ["Alarm", "glass", "pager"], "in the order a name is looked up in, whatever its case")
        XCTAssertEqual(offered.macOS, ["Basso", "Sosumi"], "a rule that names Glass plays the user's, so it is offered once")
    }

    // MARK: - The words

    func testAPartIsCalledByWhatItIs() {
        XCTAssertEqual(Text.partName(.pattern), "This pattern")
        XCTAssertEqual(Text.partName(.sound("Glass")), "Glass")
        XCTAssertEqual(Text.partName(.silence(seconds: 0.25)), "Silence, 250 milliseconds")
        XCTAssertEqual(Text.partName(.silence(seconds: 1.5)), "Silence, 1.5 seconds")
        XCTAssertEqual(Text.silenceValue(0.05), "50 milliseconds")
    }

    func testTheButtonsOfAPartSayWhichPartAndWhichWay() {
        XCTAssertEqual(Text.moveUp(.sound("Glass"), position: 2, of: 4), "Move Glass, part 2 of 4, earlier")
        XCTAssertEqual(Text.moveDown(.pattern, position: 1, of: 2), "Move This pattern, part 1 of 2, later")
        XCTAssertEqual(Text.remove(.silence(seconds: 1), position: 3, of: 3), "Remove Silence, 1 second, part 3 of 3,")
        XCTAssertEqual(Text.silenceLengthAccessibilityLabel(position: 3, of: 3), "Length of the silence that is part 3 of 3")
    }

    func testTwoPartsThatAreTheSameAreToldApartByTheirPlace() {
        var parts = SoundJoinParts()
        let first = parts.addSound("Glass")!, second = parts.addSound("Glass")!
        XCTAssertEqual(parts.position(of: first), 2)
        XCTAssertEqual(parts.position(of: second), 3)
        XCTAssertNil(parts.position(of: 99))
        XCTAssertNotEqual(Text.remove(.sound("Glass"), position: 2, of: 3), Text.remove(.sound("Glass"), position: 3, of: 3))
        parts.moveUp(second)
        XCTAssertEqual(parts.position(of: second), 2, "a part's place follows it")
    }

    func testTheJoinedNameIsAFreeNameAndSoIsEveryNameMadeOfItForAStep() {
        XCTAssertEqual(Text.joinedBaseName, "Joined")
        for role in [AlertEditing.Role.first, .repeating, .final] {
            let name = SoundSaveNaming.suggestedName(forMadeSound: Text.joinedBaseName, role: role, ownSounds: [], macOSSounds: [])
            XCTAssertEqual(SoundSaveNaming.verdict(for: name, ownSounds: [], macOSSounds: []), .free(name), "\(role)")
        }
        XCTAssertEqual(PulseDesignerState.suggestedName(for: .final, ownSounds: [], macOSSounds: [], joined: true), "Joined final")
        XCTAssertEqual(PulseDesignerState.suggestedName(for: .final, ownSounds: [], macOSSounds: []), "Pulse final")
    }

    func testEveryWayThePartsCanComeToNothingHasASentenceOfItsOwnThatSaysWhatToDo() {
        let parts: [SoundJoin.Part] = [.pattern, .sound("Glass"), .silence(seconds: 1)]
        let failures: [PulseJoinFailure] = [.notRead(name: "Glass"), .join(.noParts), .join(.onlySilence),
                                            .join(.nothingToHear(part: 1)), .join(.notANumber(part: 1)),
                                            .join(.tooLong(frames: 31 * SampleBuffer.sampleRate))]
        let sentences = failures.map { Text.joinFailure($0, parts: parts) }
        XCTAssertEqual(Set(sentences).count, failures.count)
        for sentence in sentences {
            XCTAssertTrue(sentence.hasSuffix("."), sentence)
            XCTAssertTrue(["Remove", "Add"].contains { sentence.contains($0) }, "it says what to do: \(sentence)")
        }
        XCTAssertTrue(Text.joinFailure(.join(.nothingToHear(part: 1)), parts: parts).contains("“Glass”"))
        XCTAssertTrue(Text.joinFailure(.join(.nothingToHear(part: 0)), parts: parts).contains("“This pattern”"))
        XCTAssertTrue(Text.joinFailure(.join(.nothingToHear(part: 9)), parts: parts).contains("A part"), "a place the list has not is not a trap")
    }

    func testTooLongSaysWhatThePartsComeToRoundedUpAndTheLongestASoundMayBe() {
        let frames = 30 * SampleBuffer.sampleRate + 1
        let sentence = Text.joinFailure(.join(.tooLong(frames: frames)), parts: [])
        XCTAssertTrue(sentence.contains("30.1 seconds"), "never said as the 30 it is over: \(sentence)")
        XCTAssertTrue(sentence.contains("30 seconds at most"), sentence)
    }

    func testASoundThatWasNotAddedSaysWhyAndThatItWasNot() {
        XCTAssertEqual(Text.partNotAdded("Glass", .gone), "“Glass” cannot be found, so it was not added.")
        XCTAssertEqual(Text.partNotAdded("Long", .tooLong), "“Long” is longer than 30 seconds, so it was not added.")
        XCTAssertEqual(Text.partNotAdded("Bad", .unreadable("it is empty")), "“Bad” could not be read, so it was not added: it is empty.")
        XCTAssertEqual(Text.partNotAdded("Bad", .unreadable("")), "“Bad” could not be read, so it was not added.")
    }

    func testThePartsNoteSaysNothingPlaysOverAnythingAndTheMostPartsIsTheJoinsOwn() {
        XCTAssertTrue(Text.partsNote.contains("one after another"))
        XCTAssertTrue(Text.partsNote.contains("nearly silent stays quieter"), "it does not say every part is as loud as every other")
        XCTAssertFalse(Text.partsNote.contains("each at the same level"))
        XCTAssertTrue(Text.partsNote.contains("Nothing plays over anything else"))
        XCTAssertTrue(Text.partsFull.contains("\(SoundJoin.Limits.mostParts) parts"))
    }

    func testNoNewWordIsEmptyHasSpacesAtItsEndsOrUsesTheCodesOwnTerms() {
        let words = [Text.partsLabel, Text.partsNote, Text.patternPartName, Text.addSound, Text.yourSounds, Text.macOSSounds,
                     Text.addSilence, Text.addPattern, Text.silenceLengthAccessibilityLabel(position: 1, of: 2), Text.partsFull,
                     Text.readingPart("Glass"), Text.patternNotAPart, Text.joinedBaseName]
        for word in words {
            XCTAssertFalse(word.isEmpty)
            XCTAssertEqual(word, word.trimmingCharacters(in: .whitespacesAndNewlines))
            for term in ["frame", "render", "buffer", "sample", "piece", "decode"] {
                XCTAssertFalse(word.lowercased().contains(term), "\(word) says \(term)")
            }
        }
    }
}
