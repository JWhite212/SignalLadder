import XCTest
@testable import NotificationCore

/// Every word the sheet that makes a sound shows or says (sound editor phase 2 plan, Task 4), held where the words are
/// made: that each is a plain sentence or label that is never the code's own term, what a value says in hertz,
/// milliseconds, seconds and pulses, that a sentence about a number says the number the pattern is held to, which is
/// worked out here from `PulseDesign.Limits` and not written out, and that each way a make can fail has a sentence of
/// its own that never points to replacing a sound.
final class PulseDesignTextTests: XCTestCase {
    func testTheSecondPitchsLabelSpeaksOnlyOfWhatItsSliderCanDo() {
        // The slider is drawn only while a second pitch is on, and the switch beside it is what turns it off.
        XCTAssertFalse(PulseDesignText.secondPitchAccessibilityLabel.contains("Off"))
    }

    private typealias Text = PulseDesignText
    private typealias Limits = PulseDesign.Limits

    /// The terms of the code that a person making a sound is never shown: the rule `SoundEditorText` is held to, and
    /// the words of a value's own type.
    private let jargon = ["recipe", "frame", "segment", "sidecar", "digest", "render", "excerpt", "buffer", "dBFS",
                          "SoundEdit", "nil", "Optional", "sample"]

    private let everySaveFailure: [SoundSaveFailure] = [
        .badName, .systemSound("Glass"), .alreadyExists("Alarm"), .cannotSetAside("Alarm"), .silent, .tooLong,
        .sourceChanged, .unreadable("the file is damaged"), .couldNotWrite(nil), .couldNotWrite("the disk is full"),
    ]

    /// Said by a switch with no default, so that a failure given a case without a test here is a build that fails and
    /// not a case that is never worded.
    private func isCovered(_ failure: SoundSaveFailure) -> Bool {
        switch failure {
        case .badName, .systemSound, .alreadyExists, .cannotSetAside, .silent, .tooLong, .sourceChanged, .unreadable,
             .couldNotWrite:
            return true
        }
    }

    /// Every sentence and label the sheet can show, with the arguments it can be given.
    private var everyWord: [String] {
        var words: [String] = [Text.title, Text.presetLabel, Text.levelNote, Text.pitchLabel, Text.secondPitchLabel,
                               Text.pulseLengthLabel, Text.gapLabel, Text.countLabel, Text.pitchAccessibilityLabel,
                               Text.secondPitchAccessibilityLabel, Text.pulseLengthAccessibilityLabel,
                               Text.gapAccessibilityLabel, Text.countAccessibilityLabel, Text.secondPitchSwitchLabel,
                               Text.secondPitchOff, Text.play, Text.stop, Text.make, Text.making, Text.cancel,
                               Text.previewRefused, Text.lowPitchAdvice, Text.highPitchAdvice, Text.makeSoundButton,
                               Text.baseName, Text.moreUrgent, Text.nameLabel, Text.previewFailed, Text.previewSilent,
                               Text.outputSilentNote]
        words += SoundFinding.Kind.allCases.map { Text.sentence(for: SoundFinding(kind: $0, frames: 4800, fix: nil)) }
        words += [Text.pitchValue(880), Text.secondPitchValue(nil), Text.secondPitchValue(1250.4),
                  Text.pulseLengthValue(0.08), Text.pulseLengthValue(1.5), Text.gapValue(0), Text.gapValue(0.04),
                  Text.gapValue(2), Text.countValue(1), Text.countValue(12), Text.lengthLine(frames: 100_000),
                  Text.countLowered(to: 1), Text.countLowered(to: 40)]
        words += PulseDesign.presets.map(Text.presetName)
        words += everySaveFailure.map(Text.makeFailure)
        words += Text.advice(for: PulseDesign(pitchHz: 200, secondPitchHz: 6000, pulseSeconds: 0.2, gapSeconds: 0.1, count: 2))
        words += [Text.tierWord(for: .repeating), Text.tierWord(for: .final)].compactMap { $0 }
        return words
    }

    // MARK: - All of it

    func testNoWordIsEmptyOrHasSpacesAtItsEnds() {
        for word in everyWord {
            XCTAssertFalse(word.isEmpty)
            XCTAssertEqual(word, word.trimmingCharacters(in: .whitespacesAndNewlines), word)
        }
    }

    func testNoWordUsesTheCodesOwnTermsForWhatThePersonSees() {
        for word in everyWord {
            for term in jargon {
                XCTAssertFalse(word.lowercased().contains(term.lowercased()), "“\(word)” says “\(term)”")
            }
        }
    }

    func testTheWordsTheEditorHasAreTheEditorsOwn() {
        XCTAssertEqual(Text.play, SoundEditorText.Command.play.title)
        XCTAssertEqual(Text.stop, SoundEditorText.Command.stop.title)
        XCTAssertEqual(Text.cancel, EditorText.cancel)
        XCTAssertEqual(Text.previewRefused, SoundEditorText.previewRefused)
        XCTAssertEqual(Text.lengthLine(frames: 115_200), SoundEditorText.lengthReadout(frames: 115_200))
        XCTAssertEqual([Text.title, Text.make], ["Make a Sound", "Make"])
        XCTAssertEqual(Text.nameLabel, SoundEditorText.nameLabel)
        XCTAssertEqual(Text.previewFailed, SoundEditorText.previewFailed)
        XCTAssertEqual(Text.previewSilent, SoundEditorText.previewSilent)
        XCTAssertEqual(Text.outputSilentNote, EditorText.outputSilentNote)
        for kind in SoundFinding.Kind.allCases {
            let finding = SoundFinding(kind: kind, frames: 4800, fix: nil)
            XCTAssertEqual(Text.sentence(for: finding), SoundEditorText.sentence(for: finding), "\(kind)")
        }
    }

    func testTheButtonThatOpensTheSheetSaysItAndIsNotAddSound() {
        XCTAssertEqual(Text.makeSoundButton, "Make a Sound…")
        XCTAssertNotEqual(Text.makeSoundButton, EditorText.addSound)
        XCTAssertEqual(Text.moreUrgent, "More urgent")
    }

    func testTheBaseNameIsAFreeNameAndSoIsEveryNameMadeOfItForAStep() {
        XCTAssertEqual(Text.baseName, "Pulse")
        XCTAssertEqual(SoundSaveNaming.verdict(for: Text.baseName, ownSounds: [], macOSSounds: []), .free(Text.baseName))
        for role in [AlertEditing.Role.first, .repeating, .final] {
            let name = SoundSaveNaming.suggestedName(forMadeSound: Text.baseName, role: role, ownSounds: [], macOSSounds: [])
            XCTAssertEqual(SoundSaveNaming.verdict(for: name, ownSounds: [], macOSSounds: []), .free(name), "\(role)")
        }
    }

    // MARK: - Values

    func testAPitchIsSaidInHertzToTheWholeHertz() {
        XCTAssertEqual(Text.pitchValue(880), "880 hertz")
        XCTAssertEqual(Text.pitchValue(1250.4), "1250 hertz")
        XCTAssertEqual(Text.secondPitchValue(1000), "1000 hertz")
        XCTAssertEqual(Text.secondPitchValue(nil), "Off")
    }

    func testALengthIsSaidInMillisecondsUnderASecondAndInSecondsFromThenOn() {
        let table: [(Double, String)] = [
            (0.08, "80 milliseconds"), (0.15, "150 milliseconds"), (0.001, "1 millisecond"), (0.9994, "999 milliseconds"),
            (1, "1 second"), (1.5, "1.5 seconds"), (1.25, "1.25 seconds"), (2, "2 seconds"),
        ]
        for (seconds, said) in table {
            XCTAssertEqual(Text.pulseLengthValue(seconds), said, "\(seconds)")
            XCTAssertEqual(Text.gapValue(seconds), said, "\(seconds)")
        }
        XCTAssertEqual(Text.gapValue(0), "no gap")
    }

    func testTheCountAgreesWithItsNumber() {
        XCTAssertEqual(Text.countValue(1), "1 pulse")
        XCTAssertEqual(Text.countValue(2), "2 pulses")
        XCTAssertEqual(Text.countValue(60), "60 pulses")
    }

    func testTheWholeLengthIsTheEditorsLineForThePatternsFrames() {
        let design = PulseDesign.steadyBeeps
        XCTAssertEqual(Text.lengthLine(frames: design.frameCount), "Length: 0.75 seconds")
    }

    // MARK: - What it comes to

    func testALoweredCountSaysTheCountAndTheLongestASoundMayBe() {
        let longest = NumberText.plain(SampleBuffer.seconds(frames: Limits.longestFrames))
        XCTAssertEqual(longest, "30", "the plan's thirty seconds")
        let sentence = Text.countLowered(to: 12)
        XCTAssertTrue(sentence.contains("12 pulses"), sentence)
        XCTAssertTrue(sentence.contains("\(longest) seconds"), sentence)
        XCTAssertTrue(Text.countLowered(to: 1).contains("1 pulse "), Text.countLowered(to: 1))
    }

    func testTheNoteSaysEverySoundPlaysAtOneLevelAndWhereUrgencyIs() {
        XCTAssertTrue(Text.levelNote.contains("same level"))
        for part in ["gap", "pitch", "pulses"] { XCTAssertTrue(Text.levelNote.contains(part), part) }
    }

    // MARK: - Advice

    func testAPitchBelowOrAboveTheThresholdsIsAdvisedAndOneBetweenThemIsNot() {
        let low = Limits.adviseLowPitchBelowHz
        let high = Limits.adviseHighPitchAboveHz
        XCTAssertEqual(Text.pitchAdvice(forHz: low - 1), Text.lowPitchAdvice)
        XCTAssertEqual(Text.pitchAdvice(forHz: Limits.pitchHz.lowerBound), Text.lowPitchAdvice)
        XCTAssertNil(Text.pitchAdvice(forHz: low), "at the threshold is between")
        XCTAssertNil(Text.pitchAdvice(forHz: 880))
        XCTAssertNil(Text.pitchAdvice(forHz: high))
        XCTAssertEqual(Text.pitchAdvice(forHz: high + 1), Text.highPitchAdvice)
        XCTAssertEqual(Text.pitchAdvice(forHz: Limits.pitchHz.upperBound), Text.highPitchAdvice)
        XCTAssertNil(Text.pitchAdvice(forHz: .nan))
        XCTAssertNotEqual(Text.lowPitchAdvice, Text.highPitchAdvice)
    }

    func testTheAdviceSaysTheThresholdItIsGivenAt() {
        XCTAssertTrue(Text.lowPitchAdvice.contains(Text.pitchValue(Limits.adviseLowPitchBelowHz)), Text.lowPitchAdvice)
        XCTAssertTrue(Text.highPitchAdvice.contains(Text.pitchValue(Limits.adviseHighPitchAboveHz)), Text.highPitchAdvice)
    }

    func testAPatternIsAdvisedOnceForEachSentenceInTheOrderItsPitchesAreHeard() {
        func design(_ first: Double, _ second: Double?) -> PulseDesign {
            PulseDesign(pitchHz: first, secondPitchHz: second, pulseSeconds: 0.2, gapSeconds: 0.1, count: 2)
        }
        XCTAssertEqual(Text.advice(for: design(880, nil)), [])
        XCTAssertEqual(Text.advice(for: design(880, 1000)), [])
        XCTAssertEqual(Text.advice(for: design(250, 880)), [Text.lowPitchAdvice])
        XCTAssertEqual(Text.advice(for: design(250, 260)), [Text.lowPitchAdvice], "the same sentence is not said twice")
        XCTAssertEqual(Text.advice(for: design(5000, 250)), [Text.highPitchAdvice, Text.lowPitchAdvice])
    }

    // MARK: - The patterns and the tiers

    func testEveryPresetHasAnameOfItsOwnHere() {
        let names = PulseDesign.presets.map(Text.presetName)
        XCTAssertEqual(Set(names).count, names.count)
        for preset in PulseDesign.presets {
            XCTAssertTrue(Text.hasPresetName(preset), "\(preset.id) falls back on the name it has in code")
        }
    }

    func testAPresetThatHasNoNameHereIsShownUnderItsNameInCode() {
        let unknown = PulseDesign.Preset(id: "no-such-preset", name: "Mystery", design: .steadyBeeps)
        XCTAssertFalse(Text.hasPresetName(unknown))
        XCTAssertEqual(Text.presetName(unknown), "Mystery")
    }

    func testTheLaterStepsHaveAWordAndTheFirstAlertHasNone() {
        XCTAssertNil(Text.tierWord(for: .first))
        XCTAssertEqual(Text.tierWord(for: .repeating), "repeat")
        XCTAssertEqual(Text.tierWord(for: .final), "final")
    }

    // MARK: - When a make fails

    func testEveryWayAMakeCanFailHasASentenceOfItsOwn() {
        XCTAssertTrue(everySaveFailure.allSatisfy(isCovered))
        let sentences = everySaveFailure.map(Text.makeFailure)
        XCTAssertEqual(Set(sentences).count, sentences.count, "each way is worded apart from the others")
        for sentence in sentences {
            XCTAssertFalse(sentence.isEmpty)
            XCTAssertEqual(sentence, sentence.trimmingCharacters(in: .whitespacesAndNewlines), sentence)
            XCTAssertTrue(sentence.hasSuffix(".") || sentence.hasSuffix("?"), sentence)
        }
    }

    func testNoFailureOfAMakeSaysAnythingOfSavingOrAddingASound() {
        for failure in everySaveFailure {
            let sentence = Text.makeFailure(failure)
            XCTAssertFalse(sentence.contains("Save"), sentence)
            XCTAssertFalse(sentence.lowercased().contains("save over"), sentence)
            XCTAssertFalse(sentence.contains("could not be added"), sentence)
            XCTAssertFalse(sentence.contains("Add Sound"), sentence)
        }
    }

    func testAFailureThatHasANameOrAReasonSaysIt() {
        XCTAssertTrue(Text.makeFailure(.systemSound("Glass")).contains("“Glass”"))
        XCTAssertTrue(Text.makeFailure(.alreadyExists("Alarm")).contains("“Alarm”"))
        XCTAssertTrue(Text.makeFailure(.cannotSetAside("Alarm")).contains("“Alarm”"))
        XCTAssertTrue(Text.makeFailure(.unreadable("the file is damaged")).contains("the file is damaged"))
        XCTAssertTrue(Text.makeFailure(.couldNotWrite("the disk is full")).contains("the disk is full"))
        XCTAssertEqual(Text.makeFailure(.couldNotWrite("")), Text.makeFailure(.couldNotWrite(nil)))
    }

    func testTheLengthAFailureSaysIsTheOneASoundMayBe() {
        XCTAssertTrue(Text.makeFailure(.tooLong).contains("30 seconds"), Text.makeFailure(.tooLong))
    }
}
