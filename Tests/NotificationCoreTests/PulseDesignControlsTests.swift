import XCTest
@testable import NotificationCore

/// What is on and what is off in the sheet that makes a sound (sound editor phase 2 plan, Task 4): Make is off while a
/// render is running, while the name is refused and while a make is running, and for a finding the editor stops a save
/// for; and the verdict on the name is the one Save as New gives.
final class PulseDesignControlsTests: XCTestCase {
    private let own: Set<String> = ["Alarm", "Klaxon", "Glass"]
    private let system: Set<String> = ["Glass", "Ping", "Basso"]

    private func controls(isRendering: Bool = false, verdict: SoundSaveNaming.Verdict = .free("Pulse"),
                          isMaking: Bool = false, findings: [SoundFinding] = []) -> PulseDesignControls {
        PulseDesignControls(isRendering: isRendering, verdict: verdict, isMaking: isMaking, findings: findings)
    }

    private func finding(_ kind: SoundFinding.Kind) -> SoundFinding {
        SoundFinding(kind: kind, frames: nil, fix: nil)
    }

    // MARK: - Make

    func testMakeIsOnWhenNothingIsInTheWay() {
        XCTAssertTrue(controls().canMake)
        XCTAssertEqual(controls().nameToMake, "Pulse")
        XCTAssertNil(controls(isMaking: true).nameToMake, "no name to make under while a make is off")
    }

    func testMakeIsOffWhileARenderIsRunning() {
        XCTAssertFalse(controls(isRendering: true).canMake)
    }

    func testMakeIsOffWhileTheNameIsRefusedAndForANameOfASoundTheUserHas() {
        let problems: [SoundSaveNaming.Problem] = [.blank, .tooLong, .tooLongAsAFileName, .startsWithDot, .unsafeCharacter,
                                                    .macOSSound("Glass")]
        for problem in problems {
            XCTAssertFalse(controls(verdict: .refused(problem)).canMake, "\(problem)")
            XCTAssertNil(controls(verdict: .refused(problem)).nameToMake)
        }
        // A make never replaces, so a name that Save as New would not take is not made under either.
        XCTAssertFalse(controls(verdict: .yours("Alarm")).canMake)
        XCTAssertNil(controls(verdict: .yours("Alarm")).nameToMake)
    }

    func testMakeIsOffWhileAMakeIsRunning() {
        XCTAssertFalse(controls(isMaking: true).canMake)
    }

    func testMakeIsOffForEachFindingThatStopsASaveAndOnForTheRest() {
        for kind in SoundFinding.Kind.allCases {
            let one = controls(findings: [finding(kind)])
            let stops = kind == .nothingToHear || kind == .tooLong
            XCTAssertEqual(one.canMake, !stops, "\(kind)")
            XCTAssertEqual(one.blockingFindings.isEmpty, !stops, "\(kind)")
        }
        // One that stops among advice is enough.
        let mixed = controls(findings: [finding(.tooShort), finding(.tooLong), finding(.clipping)])
        XCTAssertFalse(mixed.canMake)
        XCTAssertEqual(mixed.blockingFindings.map(\.kind), [.tooLong])
    }

    func testWhichFindingsStopAMakeIsTheEditorsOwnAnswerAndNotAListOfItsOwn() throws {
        let source = try packageCode("Sources/NotificationCore/PulseDesignControls.swift")
        XCTAssertTrue(source.contains("findings.filter(\\.blocksSaving)"))
        XCTAssertFalse(source.contains(".tooLong"), "the kinds that block are not named here, so there is no second list")
    }

    func testMakeIsOnForARealPatternAndOffForOneThatCannotBeHeard() {
        let real = PulseDesign.steadyBeeps.render()
        XCTAssertTrue(controls(findings: SoundChecks.findings(in: real)).canMake)
        let silent = SampleBuffer(channels: [[Float](repeating: 0, count: 48_000), [Float](repeating: 0, count: 48_000)])!
        let found = SoundChecks.findings(in: silent)
        XCTAssertFalse(controls(findings: found).canMake)
        XCTAssertFalse(controls(findings: found).canPlay)
    }

    // MARK: - The same decision as Save as New

    func testMakeIsOnExactlyWhenSaveAsNewIsOnForTheSameState() {
        let names = ["Pulse", "  Night Bell  ", "", "   ", "a/b", ".hidden", "Klaxon", "klaxon", "Glass", "glass"]
        for typed in names {
            for isRendering in [false, true] {
                for isMaking in [false, true] {
                    for isBlocked in [false, true] {
                        let save = SoundSaveControls(editedName: "Alarm", typedName: typed, ownSounds: own, macOSSounds: system,
                                                     isReady: true, isCatchingUp: isRendering, isSaving: isMaking,
                                                     isBlocked: isBlocked)
                        let sheet = controls(isRendering: isRendering,
                                             verdict: PulseDesignControls.verdict(for: typed, ownSounds: own, macOSSounds: system),
                                             isMaking: isMaking, findings: isBlocked ? [finding(.tooLong)] : [])
                        let state = "\(typed) rendering \(isRendering) making \(isMaking) blocked \(isBlocked)"
                        XCTAssertEqual(sheet.canMake, save.canSaveAsNew, state)
                        XCTAssertEqual(sheet.nameToMake, save.saveAsNewRequest?.name, state)
                    }
                }
            }
        }
    }

    // MARK: - The name

    func testTheVerdictOnANameIsTheOneSaveAsNewGivesForATableOfNames() {
        let tooLong = String(repeating: "a", count: SoundSaveNaming.longestName + 1)
        let tooManyBytes = String(repeating: "e\u{301}", count: SoundSaveNaming.longestNameBytes / 3 + 1)
        let accentedAtTheLimit = String(repeating: "e\u{301}", count: SoundSaveNaming.longestNameBytes / 3)
        let table: [(String, SoundSaveNaming.Verdict)] = [
            ("Pulse", .free("Pulse")),
            ("  Pulse  ", .free("Pulse")),
            ("", .refused(.blank)),
            ("   ", .refused(.blank)),
            ("a/b", .refused(.unsafeCharacter)),
            ("a:b", .refused(.unsafeCharacter)),
            (".hidden", .refused(.startsWithDot)),
            ("Klaxon", .yours("Klaxon")),
            ("klaxon", .yours("Klaxon")),
            ("Glass", .refused(.macOSSound("Glass"))),
            ("glass", .refused(.macOSSound("Glass"))),
            (tooLong, .refused(.tooLong)),
            (tooManyBytes, .refused(.tooLongAsAFileName)),
            (accentedAtTheLimit, .free(accentedAtTheLimit)),
        ]
        for (typed, expected) in table {
            let verdict = PulseDesignControls.verdict(for: typed, ownSounds: own, macOSSounds: system)
            let save = SoundSaveControls(editedName: "Alarm", typedName: typed, ownSounds: own, macOSSounds: system,
                                         isReady: true, isCatchingUp: false, isSaving: false, isBlocked: false)
            XCTAssertEqual(verdict, save.verdict, typed)
            XCTAssertEqual(verdict, SoundSaveNaming.verdict(for: typed, ownSounds: own, macOSSounds: system), typed)
            XCTAssertEqual(verdict, expected, typed)
        }
    }

    func testTheNameNoteSaysWhatIsWrongAndNeverOffersToReplace() throws {
        XCTAssertNil(controls(verdict: .free("Pulse")).nameNote)
        XCTAssertEqual(controls(verdict: .refused(.blank)).nameNote, SoundEditorText.nameProblem(.blank))
        XCTAssertEqual(controls(verdict: .refused(.macOSSound("Glass"))).nameNote, SoundEditorText.nameProblem(.macOSSound("Glass")))
        let yours = try XCTUnwrap(controls(verdict: .yours("Alarm")).nameNote)
        XCTAssertEqual(yours, SoundEditorText.nameInUse("Alarm", replaceable: false))
        XCTAssertFalse(yours.contains(SoundEditorText.save), "a make has no Save to point to")
    }

    // MARK: - Play

    func testPlayIsOnWhenThereIsSomethingToHearAndNoRenderIsRunning() {
        XCTAssertTrue(controls().canPlay)
        XCTAssertFalse(controls(isRendering: true).canPlay)
        XCTAssertFalse(controls(findings: [finding(.nothingToHear)]).canPlay)
    }

    func testPlayIsNotStoppedByAdviceOrByAMake() {
        for kind in SoundFinding.Kind.allCases where kind != .nothingToHear {
            XCTAssertTrue(controls(findings: [finding(kind)]).canPlay, "\(kind)")
        }
        XCTAssertTrue(controls(isMaking: true).canPlay)
    }

    func testPlayDoesNotWaitForAGoodName() {
        XCTAssertTrue(controls(verdict: .refused(.blank)).canPlay)
    }
}
