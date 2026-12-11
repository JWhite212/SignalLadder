import XCTest
@testable import NotificationCore

/// What the sheet that makes a sound holds and decides, apart from the work it hands to other threads (sound editor
/// phase 2 plan, Task 5): what the pattern opens on for each step of a ladder, the count that was asked for being kept
/// while the pattern is lowered to fit, and the name following its suggestion until it is typed.
final class PulseDesignerStateTests: XCTestCase {
    private typealias State = PulseDesignerState
    private let roles: [AlertEditing.Role] = [.first, .repeating, .final]

    // MARK: - What it opens on

    func testTheFirstAlertOpensOnThePresetTheRepeatOnItMoreUrgentOnceAndTheLastStepTwice() {
        let preset = PulseDesign.steadyBeeps
        XCTAssertEqual(State(role: .first).design, preset)
        XCTAssertEqual(State(role: .repeating).design, preset.moreUrgent())
        XCTAssertEqual(State(role: .final).design, preset.moreUrgent().moreUrgent())
        XCTAssertEqual(State.openingPreset, preset)
        XCTAssertEqual(roles.map(State.urgencySteps), [0, 1, 2])
    }

    func testEachLaterStepOpensOnAFasterHigherPatternWithMorePulses() {
        let first = State(role: .first).design
        let repeating = State(role: .repeating).design
        let final = State(role: .final).design
        XCTAssertLessThan(repeating.gapSeconds, first.gapSeconds)
        XCTAssertLessThan(final.gapSeconds, repeating.gapSeconds)
        XCTAssertGreaterThan(repeating.pitchHz, first.pitchHz)
        XCTAssertGreaterThan(final.pitchHz, repeating.pitchHz)
        XCTAssertGreaterThan(repeating.count, first.count)
        XCTAssertGreaterThan(final.count, repeating.count)
    }

    func testItOpensOnTheCountItCameToSoNothingIsSaidToHaveBeenLowered() {
        for role in roles {
            let state = State(role: role)
            XCTAssertEqual(state.askedCount, state.design.count, "\(role)")
            XCTAssertFalse(state.countWasLowered)
            XCTAssertNil(state.loweredCount)
        }
    }

    func testAPresetChosenIsSteppedForTheStepTheSheetWasOpenedFromAndKeepsTheName() {
        for preset in PulseDesign.presets {
            for role in roles {
                var state = State(role: role)
                state.setTypedName("Mine")
                state.choose(preset)
                XCTAssertEqual(state.design, State.pattern(startingFrom: preset.design, for: role), "\(preset.id) \(role)")
                XCTAssertEqual(state.askedCount, state.design.count)
                XCTAssertEqual(state.typedName, "Mine", "the name is left as it is")
            }
        }
        XCTAssertEqual(State.pattern(startingFrom: PulseDesign.doubleTap, for: .first), PulseDesign.doubleTap)
    }

    // MARK: - The count that was asked for

    func testALongerPulseLowersTheCountForGoodAndAShorterOneGivesItBack() {
        var state = State(role: .first)
        state.setAskedCount(60)
        state.setPulseSeconds(0.1)
        state.setGapSeconds(0.1)
        XCTAssertEqual(state.design.count, 60, "6 seconds of pulses and gaps fits")
        XCTAssertFalse(state.countWasLowered)
        state.setPulseSeconds(2)
        state.setGapSeconds(2)
        XCTAssertLessThan(state.design.count, 60, "the pattern is held to 30 seconds")
        XCTAssertEqual(state.askedCount, 60, "and what was asked for is kept")
        XCTAssertTrue(state.countWasLowered)
        XCTAssertEqual(state.loweredCount, state.design.count)
        XCTAssertLessThanOrEqual(state.design.frameCount, PulseDesign.Limits.longestFrames)
        state.setPulseSeconds(0.1)
        state.setGapSeconds(0.1)
        XCTAssertEqual(state.design.count, 60, "made shorter again, the pulses come back")
        XCTAssertFalse(state.countWasLowered)
        XCTAssertNil(state.loweredCount)
    }

    func testTheCountAskedForIsHeldToTheRangeOfACountAndNotToWhatFits() {
        var state = State(role: .first)
        state.setAskedCount(1000)
        XCTAssertEqual(state.askedCount, PulseDesign.Limits.count.upperBound)
        state.setAskedCount(-5)
        XCTAssertEqual(state.askedCount, PulseDesign.Limits.count.lowerBound)
        state.setPulseSeconds(2)
        state.setGapSeconds(2)
        state.setAskedCount(40)
        XCTAssertEqual(state.askedCount, 40, "kept though only some of them fit")
        XCTAssertEqual(state.loweredCount, state.design.count)
    }

    func testMakingItMoreUrgentStepsTheCountAskedForAndNotTheOneItCameTo() {
        var state = State(role: .first)
        state.setPulseSeconds(2)
        state.setGapSeconds(2)
        state.setAskedCount(40)
        let came = state.design.count
        state.makeMoreUrgent()
        XCTAssertEqual(state.askedCount, 42)
        XCTAssertLessThan(state.design.count, state.askedCount)
        XCTAssertGreaterThanOrEqual(state.design.count, came - 1, "from a design that holds what was asked for, and held to fit")
        var steady = State(role: .first)
        let before = steady.design
        steady.makeMoreUrgent()
        XCTAssertEqual(steady.design, before.moreUrgent())
        XCTAssertEqual(steady.askedCount, steady.design.count)
    }

    func testMoreUrgentStaysAtTheEndOfARange() {
        var state = State(role: .first)
        state.setAskedCount(PulseDesign.Limits.count.upperBound)
        state.setPitchHz(PulseDesign.Limits.pitchHz.upperBound)
        state.makeMoreUrgent()
        XCTAssertEqual(state.askedCount, PulseDesign.Limits.count.upperBound)
        XCTAssertEqual(state.design.pitchHz, PulseDesign.Limits.pitchHz.upperBound)
    }

    // MARK: - The other choices

    func testEachChoiceChangesItselfAndNothingElse() {
        var state = State(role: .first)
        let was = state.design
        state.setPitchHz(1000)
        XCTAssertEqual(state.design, PulseDesign(pitchHz: 1000, pulseSeconds: was.pulseSeconds, gapSeconds: was.gapSeconds, count: was.count))
        state.setPulseSeconds(0.3)
        XCTAssertEqual(state.design.pulseSeconds, 0.3)
        XCTAssertEqual(state.design.pitchHz, 1000)
        state.setGapSeconds(0.2)
        XCTAssertEqual(state.design.gapSeconds, 0.2)
        XCTAssertEqual(state.design.pulseSeconds, 0.3)
        state.setAskedCount(5)
        XCTAssertEqual(state.design.count, 5)
        XCTAssertEqual(state.design.gapSeconds, 0.2)
    }

    func testAChoicePastItsRangeOrNotANumberIsHeldAsTheDesignHoldsIt() {
        var state = State(role: .first)
        state.setPitchHz(.infinity)
        XCTAssertEqual(state.design.pitchHz, PulseDesign.Limits.pitchHz.upperBound)
        state.setPitchHz(.nan)
        XCTAssertEqual(state.design.pitchHz, PulseDesign.Limits.fallbackPitchHz)
        state.setPulseSeconds(-1)
        XCTAssertEqual(state.design.pulseSeconds, PulseDesign.Limits.pulseSeconds.lowerBound)
    }

    func testASecondPitchIsSwitchedOnAFifthAboveTheFirstAndOffAgain() {
        var state = State(role: .first)
        XCTAssertFalse(state.hasSecondPitch)
        state.setPitchHz(600)
        state.setSecondPitchOn(true)
        XCTAssertTrue(state.hasSecondPitch)
        XCTAssertEqual(state.design.secondPitchHz, 900)
        state.setSecondPitchHz(1200)
        XCTAssertEqual(state.design.secondPitchHz, 1200)
        state.setSecondPitchOn(true)
        XCTAssertEqual(state.design.secondPitchHz, 1200, "on again changes nothing")
        state.setSecondPitchOn(false)
        XCTAssertNil(state.design.secondPitchHz)
        XCTAssertFalse(state.hasSecondPitch)
        state.setSecondPitchOn(false)
        XCTAssertNil(state.design.secondPitchHz)
    }

    func testASecondPitchSwitchedOnAtTheTopOfTheRangeIsHeldToIt() {
        var state = State(role: .first)
        state.setPitchHz(PulseDesign.Limits.pitchHz.upperBound)
        state.setSecondPitchOn(true)
        XCTAssertEqual(state.design.secondPitchHz, PulseDesign.Limits.pitchHz.upperBound)
    }

    func testAChoiceKeepsTheSecondPitchItDoesNotChange() {
        var state = State(role: .first)
        state.setSecondPitchHz(1100)
        state.setGapSeconds(0.5)
        state.setPitchHz(700)
        state.setAskedCount(7)
        XCTAssertEqual(state.design.secondPitchHz, 1100)
    }

    // MARK: - The name

    func testTheNameIsTheSuggestionForTheStepAmongTheSoundsThatAreTaken() {
        XCTAssertEqual(State(role: .first).typedName, "Pulse")
        XCTAssertEqual(State(role: .repeating).typedName, "Pulse repeat")
        XCTAssertEqual(State(role: .final).typedName, "Pulse final")
        XCTAssertEqual(State(role: .final, ownSounds: ["pulse final"]).typedName, "Pulse final 2")
        XCTAssertEqual(State(role: .first, macOSSounds: ["Pulse"]).typedName, "Pulse 2")
        XCTAssertEqual(State(role: .first).typedName, State.suggestedName(for: .first, ownSounds: [], macOSSounds: []))
    }

    func testTheNameFollowsTheSuggestionUntilItIsTypedAndNotAfter() {
        var state = State(role: .repeating)
        XCTAssertFalse(state.nameIsEdited)
        state.refreshSuggestion(ownSounds: ["Pulse repeat"], macOSSounds: [])
        XCTAssertEqual(state.typedName, "Pulse repeat 2", "the sounds taken are known now")
        state.refreshSuggestion(ownSounds: ["Pulse repeat", "Pulse repeat 2"], macOSSounds: [])
        XCTAssertEqual(state.typedName, "Pulse repeat 3")
        XCTAssertFalse(state.nameIsEdited)
        state.setTypedName("Night page")
        XCTAssertTrue(state.nameIsEdited)
        XCTAssertEqual(state.typedName, "Night page")
        state.refreshSuggestion(ownSounds: ["Pulse repeat"], macOSSounds: [])
        XCTAssertEqual(state.typedName, "Night page", "a name that was typed is the person's")
    }

    func testClearingTheNameIsTypingItAndItIsNotPutBack() {
        var state = State(role: .first)
        state.setTypedName("")
        state.refreshSuggestion(ownSounds: [], macOSSounds: [])
        XCTAssertEqual(state.typedName, "")
    }

    func testChangingThePatternNeverChangesTheName() {
        var state = State(role: .first)
        state.setPitchHz(1500)
        state.makeMoreUrgent()
        state.choose(PulseDesign.presets[2])
        XCTAssertEqual(state.typedName, "Pulse")
        XCTAssertFalse(state.nameIsEdited)
    }

    func testEveryNameTheSheetOffersPassesTheVerdictThatMakeAsksFor() {
        for role in roles {
            var own: Set<String> = []
            for _ in 0..<4 {
                let name = State.suggestedName(for: role, ownSounds: own, macOSSounds: ["Glass"])
                XCTAssertEqual(PulseDesignControls.verdict(for: name, ownSounds: own, macOSSounds: ["Glass"]), .free(name), "\(role) \(name)")
                own.insert(name)
            }
        }
    }
}
