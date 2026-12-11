import XCTest
@testable import NotificationCore

/// A word spoken once and kept as sound (sound editor phase 2 plan, Ruling 13 and Task 8), on made-up samples: what may
/// be typed, the trim, the level, what is refused, and the word as a part of the list.
final class SoundWordTests: XCTestCase {
    private let pad = SampleBuffer.frames(seconds: SoundWord.Limits.paddingSeconds)

    /// `lead` frames of nothing, a tone of `frames` that is at `peak` at its first and last frame, and `tail` of nothing.
    private func spoken(lead: Int, frames: Int, tail: Int, peak: Float, channels: Int = 2) -> SampleBuffer {
        var wave = (0..<frames).map { peak * 0.9 * Float(sin(Double($0) * 0.3)) }
        wave[0] = peak
        wave[frames - 1] = -peak
        let all = Array(repeating: Float(0), count: lead) + wave + Array(repeating: Float(0), count: tail)
        return SampleBuffer(channels: Array(repeating: all, count: channels))!
    }

    // MARK: - What may be typed

    func testWhatIsTypedIsSpokenWithoutSpaceAtEitherEndAndWithOneSpaceBetweenWords() {
        XCTAssertEqual(SoundWord.text("database"), .success("database"))
        XCTAssertEqual(SoundWord.text("  data   base \n down\t"), .success("data base down"))
    }

    func testNothingTypedIsNotAWord() {
        XCTAssertEqual(SoundWord.text(""), .failure(.empty))
        XCTAssertEqual(SoundWord.text("  \n\t "), .failure(.empty))
    }

    func testFortyCharactersAreSpokenAndFortyOneAreNot() {
        XCTAssertEqual(SoundWord.Limits.mostCharacters, 40, "the owner's answer of 2026-12-11")
        let forty = String(repeating: "a", count: 40)
        XCTAssertEqual(SoundWord.text(forty), .success(forty))
        XCTAssertEqual(SoundWord.text(forty + "b"), .failure(.tooManyCharacters))
        // What is counted is what would be spoken: space that is dropped does not count.
        XCTAssertEqual(SoundWord.text("   " + forty + "   "), .success(forty))
    }

    // MARK: - The trim

    func testTheNothingBeforeAndAfterAWordIsCutButForALittle() throws {
        let shaped = try SoundWord.shaped(spoken(lead: 4800, frames: 9600, tail: 7200, peak: 0.8)).get()
        XCTAssertEqual(pad, 960, "a fiftieth of a second")
        XCTAssertEqual(shaped.frameCount, 9600 + 2 * pad)
        XCTAssertEqual(shaped.channelCount, 2)
        XCTAssertTrue(shaped.channels[0][0..<pad].allSatisfy { $0 == 0 })
        XCTAssertEqual(shaped.channels[0][pad], 0.8, accuracy: 1e-6, "the first frame that was heard")
        XCTAssertEqual(shaped.channels[1][pad + 9599], -0.8, accuracy: 1e-6, "and the last")
    }

    func testAWordThatBeginsAtOnceIsNotGivenWhatWasNotThere() throws {
        let shaped = try SoundWord.shaped(spoken(lead: 100, frames: 2400, tail: 50, peak: 0.8)).get()
        XCTAssertEqual(shaped.frameCount, 100 + 2400 + 50, "no more is kept at an end than there was")
    }

    func testWhatIsFarBelowTheWordsOwnPeakIsCutAndWhatIsNotIsKept() throws {
        var samples = spoken(lead: 4800, frames: 4800, tail: 4800, peak: 0.5).channels[0]
        samples[1000] = 0.5 * SoundWord.Limits.quietRatio * 0.5     // a hiss, 56 dB down: cut
        samples[3000] = 0.5 * SoundWord.Limits.quietRatio * 2       // a soft start, 44 dB down: kept
        let shaped = try SoundWord.shaped(SampleBuffer(channels: [samples, samples])!).get()
        XCTAssertEqual(shaped.frameCount, (4800 - 3000) + 4800 + 2 * pad)
    }

    func testTheTrimIsTheSameForBothChannelsAndKeepsWhatEitherHears() throws {
        let early = spoken(lead: 1000, frames: 3000, tail: 4000, peak: 0.8).channels[0]
        let late = spoken(lead: 3000, frames: 3000, tail: 2000, peak: 0.8).channels[0]
        let shaped = try SoundWord.shaped(SampleBuffer(channels: [early, late])!).get()
        XCTAssertEqual(shaped.frameCount, 5000 + 2 * pad, "from the first either hears to the last either hears")
        XCTAssertEqual(shaped.channels[0].count, shaped.channels[1].count)
    }

    // MARK: - The level

    func testAWordIsBroughtToThePeakAPatternIsRenderedAt() throws {
        for peak: Float in [0.2, 0.8, 0.95] {
            let shaped = try SoundWord.shaped(spoken(lead: 500, frames: 4000, tail: 500, peak: peak)).get()
            XCTAssertEqual(shaped.peak, PulseDesign.Shape.peak, accuracy: 1e-5, "\(peak)")
        }
    }

    func testAWordThatIsNearlyNothingIsRaisedOnlyAsFarAsAQuietFileIs() throws {
        let most = Float(pow(10, Loudness.maximumBoostDB / 20))
        let peak = PulseDesign.Shape.peak / (most * 2)
        XCTAssertTrue(Loudness.isAudible(peak: peak))
        let shaped = try SoundWord.shaped(spoken(lead: 500, frames: 4000, tail: 500, peak: peak)).get()
        XCTAssertEqual(shaped.peak, peak * most, accuracy: 1e-5)
        XCTAssertLessThan(shaped.peak, PulseDesign.Shape.peak)
    }

    // MARK: - What is refused

    func testAWordThatCameOutSilentIsRefused() {
        XCTAssertEqual(SoundWord.shaped(SampleBuffer.silence(frames: 4800)), .failure(.silent))
        XCTAssertEqual(SoundWord.shaped(SampleBuffer.silence(frames: 0)), .failure(.silent))
        let hiss = SampleBuffer(channels: [Array(repeating: Float(1e-7), count: 4800)])!
        XCTAssertEqual(SoundWord.shaped(hiss), .failure(.silent))
    }

    func testSamplesThatAreNotNumbersAreRefused() {
        var samples = spoken(lead: 10, frames: 100, tail: 10, peak: 0.5).channels[0]
        samples[50] = .nan
        XCTAssertEqual(SoundWord.shaped(SampleBuffer(channels: [samples])!), .failure(.silent))
        samples[50] = .infinity
        XCTAssertEqual(SoundWord.shaped(SampleBuffer(channels: [samples])!), .failure(.silent))
    }

    func testAWordLongerThanASpokenPartMayBeIsRefusedAndOneThatIsJustThatLongIsNot() throws {
        let most = SoundWord.Limits.mostFrames
        XCTAssertEqual(most, 15 * 48_000)
        XCTAssertEqual(SoundWord.shaped(spoken(lead: 0, frames: most + 1, tail: 0, peak: 0.8, channels: 1)), .failure(.tooLong))
        XCTAssertEqual(try SoundWord.shaped(spoken(lead: 0, frames: most, tail: 0, peak: 0.8, channels: 1)).get().frameCount, most)
        // What is trimmed away does not count against it.
        XCTAssertEqual(try SoundWord.shaped(spoken(lead: 48_000, frames: most - 2 * pad, tail: 48_000, peak: 0.8, channels: 1)).get().frameCount, most)
    }

    // MARK: - A word as a part

    func testAWordIsAddedAsAPartUnderThePartsOwnNumber() throws {
        var parts = SoundJoinParts()
        let upcoming = parts.upcomingID
        let id = try XCTUnwrap(parts.addWord("database", voiceName: "Daniel"))
        XCTAssertEqual(id, upcoming, "what was spoken is kept under the number before the part is added")
        XCTAssertEqual(parts.parts, [.pattern, .word(SoundWord.Spoken(key: id, text: "database", voiceName: "Daniel"))])
        XCTAssertTrue(parts.parts[1].isAudio)
        XCTAssertNil(parts.parts[1].silenceSeconds)
        XCTAssertFalse(parts.isPatternAlone)
        XCTAssertEqual(parts.soundNames, [], "a word is not a sound of the folder")
    }

    func testTheSameWordTwiceIsTwoPartsEachSpokenForItself() throws {
        var parts = SoundJoinParts()
        let first = try XCTUnwrap(parts.addWord("down", voiceName: "Daniel"))
        let second = try XCTUnwrap(parts.addWord("down", voiceName: "Daniel"))
        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(parts.parts[1], parts.parts[2])
    }

    func testNoWordIsAddedToAListThatIsFull() {
        var parts = SoundJoinParts()
        while parts.canAdd { parts.addSilence() }
        let before = parts
        XCTAssertNil(parts.addWord("down", voiceName: "Daniel"))
        XCTAssertEqual(parts, before)
    }

    func testAWordIsJoinedAsWhatWasSpokenAndOneThatWasNotSpokenIsNotJoined() throws {
        var parts = SoundJoinParts()
        let id = try XCTUnwrap(parts.addWord("database", voiceName: "Daniel"))
        let pattern = spoken(lead: 0, frames: 1000, tail: 0, peak: 0.8)
        let word = spoken(lead: 0, frames: 700, tail: 0, peak: 0.8)
        XCTAssertEqual(try parts.pieces(pattern: pattern, sounds: [:], words: [id: word]).get(), [.audio(pattern), .audio(word)])
        XCTAssertEqual(parts.pieces(pattern: pattern, sounds: [:], words: [id + 1: word]),
                       .failure(SoundJoinParts.MissingSound(name: "")), "and what was typed is not what it is called")
        XCTAssertEqual(parts.pieces(pattern: pattern, sounds: ["database": word]),
                       .failure(SoundJoinParts.MissingSound(name: "")), "a sound of the word's name is not the word")
        XCTAssertEqual(parts.wordKeys, [id])
        parts.remove(id)
        XCTAssertEqual(parts.wordKeys, [])
    }

    func testTheRenderOfPartsWithAWordIsThePatternAndThenTheWord() throws {
        var parts = SoundJoinParts()
        let id = try XCTUnwrap(parts.addWord("database", voiceName: "Daniel"))
        let design = PulseDesign.presets[0].design
        let word = spoken(lead: 0, frames: 9600, tail: 0, peak: 0.8)
        let made = try PulseDesignRendering.render(design, parts: parts, sounds: [:], words: [id: word], ruleGainDB: 0).get()
        XCTAssertEqual(made.samples.frameCount, design.frameCount + 9600)
        XCTAssertEqual(Array(made.samples.channels[0].suffix(9600)), word.channels[0])
        let unspoken = PulseDesignRendering.render(design, parts: parts, sounds: [:], ruleGainDB: 0)
        XCTAssertEqual(unspoken, .failure(.notRead(name: "")))
        let said = PulseDesignText.joinFailure(.notRead(name: ""), parts: parts.parts)
        XCTAssertEqual(said, "A word has not been spoken, so it cannot be a part. Remove it.")
        XCTAssertFalse(said.contains("database"), "the word is not said back")
    }

    func testASheetWithAWordSuggestsTheNameOfAJoinedSound() {
        var state = PulseDesignerState(role: .first)
        XCTAssertEqual(state.typedName, PulseDesignText.baseName)
        XCTAssertNotNil(state.addWord("database", voiceName: "Daniel"))
        XCTAssertEqual(state.typedName, PulseDesignText.joinedBaseName)
        XCTAssertEqual(state.parts.parts.count, 2)
    }

    // MARK: - The words

    func testARowNamesTheWordAndItsVoiceAndItsButtonsSayWhichPart() {
        let part = SoundJoin.Part.word(SoundWord.Spoken(key: 3, text: "database", voiceName: "Daniel"))
        XCTAssertEqual(PulseDesignText.partName(part), "“database”, spoken by Daniel")
        XCTAssertEqual(PulseDesignText.remove(part, position: 2, of: 2), "Remove “database”, spoken by Daniel, part 2 of 2")
    }

    func testWhatIsSaidOfAWordThatIsTooLongSaysTheLimitAndNothingIsSaidOfOneThatIsNot() throws {
        XCTAssertNil(PulseDesignText.wordProblem(""))
        XCTAssertNil(PulseDesignText.wordProblem("database down"))
        let said = try XCTUnwrap(PulseDesignText.wordProblem(String(repeating: "a", count: 41)))
        XCTAssertTrue(said.contains("40 characters"))
        XCTAssertFalse(said.contains("aaa"), "the word is not said back")
        XCTAssertTrue(PulseDesignText.wordAccessibilityLabel.contains("40 characters"))
    }

    func testEveryWayAWordIsNotAddedHasItsOwnSentence() {
        let failures: [SoundWord.Failure] = [.empty, .tooManyCharacters, .alertPlaying, .voiceMissing, .voiceUnplayable,
                                             .timedOut, .tooLong, .silent]
        let said = failures.map(PulseDesignText.wordNotAdded)
        XCTAssertEqual(Set(said).count, failures.count)
        for sentence in said {
            XCTAssertTrue(sentence.hasSuffix("."), sentence)
            XCTAssertFalse(sentence.contains("  "), sentence)
        }
        XCTAssertTrue(PulseDesignText.wordNotAdded(.alertPlaying).contains("alert is playing"))
        XCTAssertTrue(PulseDesignText.wordNotAdded(.tooLong).contains("15 seconds"))
    }

    // MARK: - The voice the sheet starts on

    func testTheSheetStartsOnTheVoiceTheStepsAlertSpeaksWith() {
        let rule = Rule(name: "Prod", condition: .field(.title, .contains, "down"),
                        alert: .soundAndSpeak(soundName: "Glass", soundGainDB: 0, speech: SpeechAction(voiceIdentifier: "one")),
                        escalation: Escalation(tier2: PanelAlert(),
                                               tier3: RepeatAlert(action: .speak(SpeechAction(voiceIdentifier: "three"))),
                                               tier4: FinalAlert(action: .alert(.speak(SpeechAction(voiceIdentifier: "four"))))))
        XCTAssertEqual(AlertEditing.speechVoice(for: .first, in: rule), "one")
        XCTAssertEqual(AlertEditing.speechVoice(for: .repeating, in: rule), "three")
        XCTAssertEqual(AlertEditing.speechVoice(for: .final, in: rule), "four")
    }

    func testAStepThatDoesNotSpeakOrIsNotThereGivesNoVoice() {
        let quiet = Rule(name: "Prod", condition: .field(.title, .contains, "down"), alert: .sound(name: "Glass", gainDB: 0),
                         escalation: nil)
        XCTAssertNil(AlertEditing.speechVoice(for: .first, in: quiet))
        XCTAssertNil(AlertEditing.speechVoice(for: .repeating, in: quiet))
        XCTAssertNil(AlertEditing.speechVoice(for: .final, in: quiet))
    }
}
