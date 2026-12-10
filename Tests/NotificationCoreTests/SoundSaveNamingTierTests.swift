import XCTest
@testable import NotificationCore

/// The name suggested for a sound that is made (sound editor phase 2 plan, Task 4): the base for the first alert,
/// "<base> repeat" for the repeat and "<base> final" for the last step, then with a number; never a macOS sound's
/// name, never a name the user has in any letter case, and within the limit in bytes as the folder stores a name, so
/// that every name offered is one Save as New would take.
final class SoundSaveNamingTierTests: XCTestCase {
    private let macOS: Set<String> = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse", "Ping", "Pop",
                                      "Purr", "Sosumi", "Submarine", "Tink"]
    private let roles: [AlertEditing.Role] = [.first, .repeating, .final]

    private func suggestion(_ base: String, _ role: AlertEditing.Role, own: Set<String> = [], macOS: Set<String>? = nil) -> String {
        SoundSaveNaming.suggestedName(forMadeSound: base, role: role, ownSounds: own, macOSSounds: macOS ?? self.macOS)
    }

    // MARK: - The tiers

    func testEachTierHasItsOwnName() {
        XCTAssertEqual(suggestion("Pulse", .first), "Pulse")
        XCTAssertEqual(suggestion("Pulse", .repeating), "Pulse repeat")
        XCTAssertEqual(suggestion("Pulse", .final), "Pulse final")
    }

    func testANameThatIsTakenGetsTheNextNumberThatIsFreeAfterTheTierWord() {
        XCTAssertEqual(suggestion("Pulse", .first, own: ["Pulse"]), "Pulse 2")
        XCTAssertEqual(suggestion("Pulse", .repeating, own: ["Pulse repeat"]), "Pulse repeat 2")
        XCTAssertEqual(suggestion("Pulse", .final, own: ["Pulse final", "Pulse final 2"]), "Pulse final 3")
        XCTAssertEqual(suggestion("Pulse", .repeating, own: ["Pulse repeat", "Pulse repeat 2", "Pulse repeat 3", "Pulse repeat 5"]),
                       "Pulse repeat 4")
    }

    func testOnlyTheNameOfItsOwnTierIsTakenIntoAccount() {
        // The first alert's sound being there does not move the repeat's name.
        XCTAssertEqual(suggestion("Pulse", .repeating, own: ["Pulse"]), "Pulse repeat")
        XCTAssertEqual(suggestion("Pulse", .final, own: ["Pulse", "Pulse repeat"]), "Pulse final")
    }

    func testALetterThatFoldsToTwoIsComparedAsTheVerdictComparesIt() {
        // "ß" and "SS", and the "ﬁ" ligature and "FI", are one name to the folder's comparison though their lowercased
        // forms differ, so a name offered must be judged free by the comparison the verdict itself makes.
        for (base, own) in [("Straße", "STRASSE"), ("ﬁsh", "FISH")] {
            for role in roles {
                let word = PulseDesignText.tierWord(for: role).map { " " + $0.uppercased() } ?? ""
                let taken: Set<String> = [own + word]
                let offered = suggestion(base, role, own: taken)
                XCTAssertEqual(SoundSaveNaming.verdict(for: offered, ownSounds: taken, macOSSounds: macOS), .free(offered),
                               "\(base) for \(role) was offered as \(offered)")
            }
        }
        let edited = SoundSaveNaming.suggestedName(for: "Straße", ownSounds: ["STRASSE 2"], macOSSounds: macOS)
        XCTAssertEqual(SoundSaveNaming.verdict(for: edited, ownSounds: ["STRASSE 2"], macOSSounds: macOS), .free(edited))
    }

    func testTheNameIsComparedIgnoringCaseAsTheLibraryComparesIt() {
        XCTAssertEqual(suggestion("Pulse", .repeating, own: ["PULSE REPEAT"]), "Pulse repeat 2")
        XCTAssertEqual(suggestion("Pulse", .first, own: ["pulse"]), "Pulse 2")
        XCTAssertEqual(suggestion("Pulse", .final, own: [], macOS: ["pulse FINAL"]), "Pulse final 2")
    }

    func testAMacOSSoundsNameIsNeverSuggested() {
        XCTAssertEqual(suggestion("Glass", .first), "Glass 2")
        XCTAssertEqual(suggestion("glass", .first), "glass 2")
        XCTAssertEqual(suggestion("Ping", .repeating), "Ping repeat", "the word makes it a name macOS does not have")
        XCTAssertEqual(suggestion("Tink", .final, macOS: ["Tink final", "Tink final 2"]), "Tink final 3")
        XCTAssertEqual(suggestion("Tink", .first, own: ["Tink 2"], macOS: ["Tink"]), "Tink 3")
    }

    func testABlankBaseIsCalledSoundAndItsSpacesAreNotKept() {
        XCTAssertEqual(suggestion("", .first), "Sound")
        XCTAssertEqual(suggestion("   ", .repeating), "Sound repeat")
        XCTAssertEqual(suggestion("  Pulse  ", .final), "Pulse final")
    }

    // MARK: - The limit

    func testABaseAtTheLimitInCharactersIsCutSoTheWordFitsAndNotTheWord() {
        let base = String(repeating: "x", count: SoundSaveNaming.longestName)
        XCTAssertEqual(suggestion(base, .first), base, "the plain name fits as it is")
        let repeatName = suggestion(base, .repeating)
        XCTAssertEqual(repeatName.count, SoundSaveNaming.longestName)
        XCTAssertTrue(repeatName.hasSuffix(" repeat"))
        XCTAssertTrue(repeatName.hasPrefix(String(repeating: "x", count: SoundSaveNaming.longestName - " repeat".count)))
        let taken = suggestion(base, .repeating, own: [repeatName])
        XCTAssertEqual(taken.count, SoundSaveNaming.longestName)
        XCTAssertTrue(taken.hasSuffix(" repeat 2"), taken)
        XCTAssertNotEqual(taken, repeatName)
        XCTAssertTrue(suggestion(base, .final, own: [suggestion(base, .final)]).hasSuffix(" final 2"))
    }

    func testABaseAtTheLimitInBytesIsCutByWholeLettersAsTheFolderStoresThem() {
        // 65 accented letters are 195 bytes as stored, which fits; the word does not.
        let accented = String(repeating: "e\u{301}", count: SoundSaveNaming.longestNameBytes / 3)
        XCTAssertEqual(SoundSaveNaming.fileNameBytes(of: accented), 195)
        XCTAssertEqual(suggestion(accented, .first), accented)
        for role in [AlertEditing.Role.repeating, .final] {
            let word = " " + (PulseDesignText.tierWord(for: role) ?? "")
            let name = suggestion(accented, role)
            XCTAssertLessThanOrEqual(SoundSaveNaming.fileNameBytes(of: name), SoundSaveNaming.longestNameBytes)
            XCTAssertTrue(name.hasSuffix(word), name)
            let head = String(name.dropLast(word.count))
            XCTAssertFalse(head.isEmpty)
            XCTAssertTrue(head.allSatisfy { String($0) == "e\u{301}" }, "only whole letters are left: \(name)")
            XCTAssertEqual(SoundSaveNaming.fileNameBytes(of: name), 189 + word.count, "as many letters as fit and no fewer")
        }
        // Korean syllables are 9 bytes each, so a long run of them is cut a syllable at a time.
        let korean = String(repeating: "\u{D55C}", count: 40)
        let name = suggestion(korean, .repeating, own: [suggestion(korean, .repeating)])
        XCTAssertLessThanOrEqual(SoundSaveNaming.fileNameBytes(of: name), SoundSaveNaming.longestNameBytes)
        XCTAssertTrue(name.hasSuffix(" repeat 2"), name)
    }

    // MARK: - Every name offered is one Save as New takes

    func testEveryNameOfferedIsFreeForSaveAsNewAndNeverTakenOrAMacOSSound() {
        let bases = ["Pulse", "Glass", "glass", "", "  ", "Pulse 2", String(repeating: "x", count: 100),
                     String(repeating: "x", count: 101), String(repeating: "e\u{301}", count: 65),
                     String(repeating: "\u{D55C}", count: 40), "Sound"]
        var own: Set<String> = []
        for number in 2...12 {
            for stem in ["Pulse", "Pulse repeat", "Pulse final", "Sound", "Sound repeat", "Sound final", "Glass", "glass"] {
                own.insert("\(stem) \(number)")
            }
        }
        own.formUnion(["Pulse", "PULSE REPEAT", "pulse final", "Sound", "Sound repeat"])
        for base in bases {
            for role in roles {
                for taken in [Set<String>(), own] {
                    let name = suggestion(base, role, own: taken)
                    let state = "\(base.prefix(12)) \(role) -> \(name)"
                    XCTAssertEqual(SoundSaveNaming.verdict(for: name, ownSounds: taken, macOSSounds: macOS), .free(name), state)
                    XCTAssertFalse(macOS.contains { $0.caseInsensitiveCompare(name) == .orderedSame }, state)
                    XCTAssertFalse(taken.contains { $0.caseInsensitiveCompare(name) == .orderedSame }, state)
                    XCTAssertLessThanOrEqual(name.count, SoundSaveNaming.longestName, state)
                    XCTAssertLessThanOrEqual(SoundSaveNaming.fileNameBytes(of: name), SoundSaveNaming.longestNameBytes, state)
                    let save = SoundSaveControls(editedName: "Alarm", typedName: name, ownSounds: taken, macOSSounds: macOS,
                                                 isReady: true, isCatchingUp: false, isSaving: false, isBlocked: false)
                    XCTAssertTrue(save.canSaveAsNew, state)
                }
            }
        }
    }

    func testTheSuggestionForAnEditedSoundIsAsItWas() {
        // The cut is shared with the suggestion for an edited sound, which this must not have changed.
        XCTAssertEqual(SoundSaveNaming.suggestedName(for: "Alarm", ownSounds: ["Alarm"], macOSSounds: macOS), "Alarm 2")
        let long = String(repeating: "x", count: 100)
        let name = SoundSaveNaming.suggestedName(for: long, ownSounds: [], macOSSounds: macOS)
        XCTAssertEqual(name.count, 100)
        XCTAssertTrue(name.hasSuffix(" 2"))
    }
}
