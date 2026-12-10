import XCTest
@testable import NotificationCore

/// `SoundMaker` is read as text, since what has to hold of it is where its one way of giving a sound a name is, and
/// what it never does: it calls the one install, once, without replacing, deletes nothing but the file it staged,
/// and touches no folder of edits (sound editor phase 2 plan, Rulings 1 and 2).
final class SoundMakerWiringTests: XCTestCase {
    private func maker() throws -> String { try packageCode("Sources/AlertAudio/SoundMaker.swift") }

    func testItCallsTheOneInstallOnceAndNeverToReplace() throws {
        let code = try maker()
        XCTAssertEqual(count(".install(", in: code), 1)
        XCTAssertEqual(count("installer.install(staged, as: name, replacing: false)", in: code), 1)
        XCTAssertEqual(count("replacing: true", in: code), 0)
        XCTAssertEqual(count("replacing:", in: code), 1, "no other place names whether to replace")
        XCTAssertTrue(code.contains("installer.move = move"), "its rename seam is the one the install renames through")
        XCTAssertEqual(count("SoundInstall(library: library)", in: code), 1)
    }

    func testItDeletesNothingButTheFileItStaged() throws {
        let code = try maker()
        XCTAssertEqual(count("removeItem(", in: code), 1)
        XCTAssertTrue(code.contains("try? files.removeItem(at: staged)"))
        XCTAssertEqual(count("trashItem(", in: code), 0)
        XCTAssertEqual(count(".moveItem(", in: code), 1, "only the seam's default: nothing is set aside, named or put back here")
        XCTAssertEqual(count("rmdir(", in: code), 0)
        XCTAssertEqual(count("setAside", in: code), 0)
    }

    func testItWritesNoRecipeNoSourceAndNothingInTheFolderOfEdits() throws {
        let code = try maker()
        for word in [".edits", "editsFolderName", "sidecar(", "keepSource", "keepRecipe", "recipePrefix", "SoundRecipe",
                     "SoundRender", "removeEditsFolderIfEmpty", "createDirectory(at: folder.appendingPathComponent"] {
            XCTAssertEqual(count(word, in: code), 0, word)
        }
        XCTAssertEqual(count("createDirectory(", in: code), 1, "the sounds folder, and no other")
        XCTAssertTrue(code.contains("try files.createDirectory(at: folder, withIntermediateDirectories: true)"))
    }

    func testItWritesTheWayASavedEditIsWrittenAndChecksItAsAnAddedSoundIs() throws {
        let code = try maker()
        XCTAssertEqual(count("try SoundEditStore.write(samples, to: staged)", in: code), 1)
        XCTAssertEqual(count("try SoundImport.check(staged)", in: code), 1)
        XCTAssertEqual(count("AVAudioFile", in: code), 0, "no writer of its own")
        let store = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        XCTAssertEqual(count("\nstatic func write(_ samples: SampleBuffer, to url: URL) throws {", in: "\n" + store), 1)
        XCTAssertEqual(count("try Self.write(rendered, to: stagedSound)", in: store), 1, "and a save still writes through it")
    }

    func testTheOrderIsNameThenStoppedReplaceThenTheNamesThenTheWriteThenTheCheckThenTheInstall() throws {
        let make = try body(of: "public func make(samples: SampleBuffer, as name: String) -> Result<String, SoundSaveFailure> {",
                            in: try maker())
        let steps = [
            "guard SoundInstall.isSafeToSave(name: name) else { return .failure(.badName) }",
            "installer.recoverSetAsideSounds()",
            "if let system = library.systemName(matching: name)",
            "if let existing = library.customFiles(named: name).first {",
            "try files.createDirectory(at: folder, withIntermediateDirectories: true)",
            "SoundInstall.removeStaleStagedCopies(in: folder)",
            "try SoundEditStore.write(samples, to: staged)",
            "try SoundImport.check(staged)",
            "installer.install(staged, as: name, replacing: false)",
        ]
        var last = make.startIndex
        for step in steps {
            let at = try position(of: step, in: make)
            XCTAssertGreaterThan(at, last, "\(step) is out of its place")
            last = at
        }
    }

    func testItTakesNoLockOfItsOwnAndTheInstallTakesTheFoldersForTheGivingOfTheName() throws {
        let code = try maker()
        XCTAssertEqual(count("whileTheFolderIsUntouched", in: code), 0)
        XCTAssertEqual(count("folderLock", in: code), 0)
        XCTAssertEqual(count("NSLock", in: code), 0)
        let installer = try packageCode("Sources/AlertAudio/SoundInstall.swift")
        let install = try body(of: "public func install(_ staged: URL, as name: String, replacing: Bool) -> Result<String, SoundImport.Refusal> {",
                               in: installer)
        XCTAssertTrue(install.contains("try giveName(name, to: staged, type: held.type, attempt: held.attempt, replacing: replacing)"))
        XCTAssertLessThan(try position(of: "try Self.whileTheFolderIsUntouched {", in: install),
                          try position(of: "try giveName(", in: install), "the one place a name is given is under the lock")
        let give = try body(of: "private func giveName(_ name: String, to staged: URL, type: String, attempt: String, replacing: Bool) throws -> String {",
                            in: installer)
        XCTAssertLessThan(try position(of: "if !existing.isEmpty && !replacing {", in: give),
                          try position(of: "try move(staged, destination)", in: give),
                          "a taken name is refused where the rename is, under the same lock")
    }

    func testNothingElseInTheAppCallsItYet() throws {
        // Phase 2's sheet is the first caller (Task 5), which waits for the owner's word.
        XCTAssertEqual(count("SoundMaker", in: try packageCode("Sources/SignalLadder/RuleEditorModel.swift")), 0)
    }
}
