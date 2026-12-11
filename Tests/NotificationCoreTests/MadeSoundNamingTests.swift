import XCTest
@testable import NotificationCore

/// What a sound made in the sheet does to the rule it was made for (sound editor phase 2 plan, Task 5): the alert of
/// the step the sheet was opened from names it, as a change to the draft, and no other alert does. And that a rule set
/// naming made sounds is the file it was: `rules.json` does not change (Ruling 3).
final class MadeSoundNamingTests: XCTestCase {
    private let speech = SpeechAction(voiceIdentifier: "com.apple.voice.compact.en-GB.Daniel")

    private func ladder(first: AlertAction? = .sound(name: "Glass", gainDB: -3),
                        repeating: AlertAction = .soundAndSpeak(soundName: "Ping", soundGainDB: 4, speech: SpeechAction(voiceIdentifier: "v")),
                        final: FinalAction = .alert(.sound(name: "Sosumi", gainDB: 6))) -> Rule {
        Rule(name: "Prod", condition: .field(.title, .contains, "down"), alert: first,
             escalation: Escalation(tier2: PanelAlert(), tier3: RepeatAlert(action: repeating), tier4: FinalAlert(action: final)))
    }

    // MARK: - Each step and no other

    func testAMakeFromTheFirstAlertChangesTheFirstAlertsSoundAndNoOther() {
        let rule = ladder()
        let made = AlertEditing.naming(made: "Pulse", for: .first, in: rule)
        XCTAssertEqual(made.alert, .sound(name: "Pulse", gainDB: -3), "the gain is the alert's own")
        XCTAssertEqual(made.escalation, rule.escalation, "the repeat and the last step are as they were")
        XCTAssertEqual(made.name, rule.name)
        XCTAssertEqual(made.condition, rule.condition)
    }

    func testAMakeFromTheRepeatChangesTheRepeatsSoundAndNoOther() {
        let rule = ladder()
        let made = AlertEditing.naming(made: "Pulse repeat", for: .repeating, in: rule)
        XCTAssertEqual(made.escalation?.tier3?.action, .soundAndSpeak(soundName: "Pulse repeat", soundGainDB: 4, speech: SpeechAction(voiceIdentifier: "v")),
                       "its gain and its speech are kept")
        XCTAssertEqual(made.alert, rule.alert, "the first alert is as it was")
        XCTAssertEqual(made.escalation?.tier4, rule.escalation?.tier4)
        XCTAssertEqual(made.escalation?.tier2, rule.escalation?.tier2)
        XCTAssertEqual(made.escalation?.tier3?.intervalSeconds, rule.escalation?.tier3?.intervalSeconds)
        XCTAssertEqual(made.escalation?.tier3?.maxRepeats, rule.escalation?.tier3?.maxRepeats)
    }

    func testAMakeFromTheLastStepChangesTheLastStepsSoundAndNoOther() {
        let rule = ladder()
        let made = AlertEditing.naming(made: "Pulse final", for: .final, in: rule)
        XCTAssertEqual(made.escalation?.tier4?.action, .alert(.sound(name: "Pulse final", gainDB: 6)))
        XCTAssertEqual(made.escalation?.tier4?.afterSeconds, rule.escalation?.tier4?.afterSeconds)
        XCTAssertEqual(made.alert, rule.alert)
        XCTAssertEqual(made.escalation?.tier3, rule.escalation?.tier3)
        XCTAssertEqual(made.escalation?.tier2, rule.escalation?.tier2)
    }

    func testTheSameNameOnTwoStepsIsStillOnlyTheStepItWasMadeFrom() {
        let rule = ladder(first: .sound(name: "Glass", gainDB: 0), repeating: .sound(name: "Glass", gainDB: 0),
                          final: .alert(.sound(name: "Glass", gainDB: 0)))
        for role in [AlertEditing.Role.first, .repeating, .final] {
            let made = AlertEditing.naming(made: "Pulse", for: role, in: rule)
            let named = [made.alert?.soundName, made.escalation?.tier3?.action.soundName,
                         made.escalation?.tier4?.action.alertAction?.soundName]
            XCTAssertEqual(named.filter { $0 == "Pulse" }.count, 1, "\(role)")
            XCTAssertEqual(named.filter { $0 == "Glass" }.count, 2, "\(role)")
        }
    }

    func testAStepWithNoSoundToChooseIsLeftAsItIs() {
        let speaking = ladder(first: .speak(speech), repeating: .speak(speech))
        for role in [AlertEditing.Role.first, .repeating] {
            XCTAssertEqual(AlertEditing.naming(made: "Pulse", for: role, in: speaking), speaking, "\(role): speech has no sound")
        }
        let silent = ladder(first: nil, repeating: .silent, final: .alert(.silent))
        for role in [AlertEditing.Role.first, .repeating, .final] {
            XCTAssertEqual(AlertEditing.naming(made: "Pulse", for: role, in: silent), silent, "\(role)")
        }
        let shortcut = ladder(final: .shortcut(name: "Page me"))
        XCTAssertEqual(AlertEditing.naming(made: "Pulse final", for: .final, in: shortcut), shortcut, "a last step that runs a Shortcut")
    }

    func testARuleWithNoLadderIsLeftAloneByTheStepsItDoesNotHave() {
        let alone = Rule(name: "Once", condition: .field(.title, .contains, "x"), alert: .sound(name: "Glass", gainDB: 0))
        XCTAssertEqual(AlertEditing.naming(made: "Pulse", for: .repeating, in: alone), alone)
        XCTAssertEqual(AlertEditing.naming(made: "Pulse", for: .final, in: alone), alone)
        XCTAssertEqual(AlertEditing.naming(made: "Pulse", for: .first, in: alone).alert, .sound(name: "Pulse", gainDB: 0))
    }

    // MARK: - rules.json does not change

    func testTheRulesFileIsStillAtVersionSix() {
        XCTAssertEqual(RuleSetCodec.currentVersion, 6)
    }

    func testARuleSetThatNamesMadeSoundsIsWrittenAtTheVersionItHadAndReadBackUnchanged() throws {
        var rule = ladder(first: .sound(name: "Pulse", gainDB: 0), repeating: .sound(name: "Pulse repeat", gainDB: 0),
                          final: .alert(.sound(name: "Pulse final", gainDB: 0)))
        let before = try RuleSetCodec.encode([ladder(first: .sound(name: "Glass", gainDB: 0), repeating: .sound(name: "Ping", gainDB: 0),
                                                     final: .alert(.sound(name: "Sosumi", gainDB: 0)))])
        let after = try RuleSetCodec.encode([rule])
        XCTAssertEqual(try version(of: after), try version(of: before), "a sound's name is not what a file's version is for")
        XCTAssertEqual(try version(of: after), 4, "the lowest that holds a ladder")
        let (rules, problems) = try RuleSetCodec.decode(after)
        XCTAssertEqual(problems, [])
        XCTAssertEqual(rules, [rule])
        XCTAssertEqual(try RuleSetCodec.encode(rules), after, "written back as it was")

        rule.condition = .and([.field(.title, .contains, "down"), .screenLocked(true)])
        let six = try RuleSetCodec.encode([rule])
        XCTAssertEqual(try version(of: six), 6)
        let (again, sixProblems) = try RuleSetCodec.decode(six)
        XCTAssertEqual(sixProblems, [])
        XCTAssertEqual(again, [rule])
        XCTAssertEqual(try RuleSetCodec.encode(again), six)
    }

    func testASoundMadeForEachStepIsAlsoWhatTheEditorWritesAtThatVersion() throws {
        let rule = AlertEditing.naming(made: "Pulse final", for: .final,
                                       in: AlertEditing.naming(made: "Pulse repeat", for: .repeating,
                                                               in: AlertEditing.naming(made: "Pulse", for: .first, in: ladder())))
        let written = try RuleSetCodec.encode([rule])
        XCTAssertEqual(try version(of: written), 4)
        XCTAssertEqual(try RuleSetCodec.decode(written).rules, [rule])
        XCTAssertEqual([rule.alert?.soundName, rule.escalation?.tier3?.action.soundName, rule.escalation?.tier4?.action.alertAction?.soundName],
                       ["Pulse", "Pulse repeat", "Pulse final"])
    }

    private func version(of data: Data) throws -> Int {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(object["version"] as? Int)
    }
}
