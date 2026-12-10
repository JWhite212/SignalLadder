import XCTest
@testable import NotificationCore

/// What has to hold of the files that open and save a sound, read as text, since the lines that carry a
/// decision to the disk are what a test of behaviour cannot tell are the only ones: that the player and
/// the editor decode alike, that a saved sound gets its name from the one step that can lose a sound and
/// from nowhere else, and that the work of opening and saving belongs to no actor (sound editor plan,
/// Task 5). The behaviour is held by `SoundEditStoreTests` and `SoundDecodingTests`, against real folders.
final class SoundEditStoreWiringTests: XCTestCase {
    func testThePlayerReadsEverySoundThroughTheDecodingTheEditorUses() throws {
        let player = try packageCode("Sources/AlertAudio/AlertPlayer.swift")
        let load = try body(of: "private func load(_ file: AVAudioFile, from url: URL, as name: String) throws -> (buffer: AVAudioPCMBuffer, peak: Float) {",
                            in: player)
        XCTAssertTrue(load.contains("let converted = try decode(file)"))
        XCTAssertTrue(player.contains("{ try SoundDecoding.decode($0, maximumSeconds: AlertPlayer.maximumSeconds) }"), "which is the decoding's")
        XCTAssertTrue(player.contains("return try SoundDecoding.open(url)"), "and so is the opening")
        XCTAssertEqual(count("AVAudioFile(forReading", in: player), 0, "the player opens no file of its own")
        XCTAssertEqual(count("AVAudioConverter(", in: player), 0, "and converts nothing of its own")
        XCTAssertTrue(player.contains("static let format = SoundDecoding.format"), "its graph is connected to the format the editor edits in")

        let editor = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        XCTAssertEqual(count("try SoundDecoding.samples(of:", in: editor), 1)
        XCTAssertEqual(count("AVAudioFile(forReading", in: editor), 0)
    }

    func testAnAlertAndTheEditorFindAndOpenASoundUnderTheFolderLockAndReadItAfterIt() throws {
        let player = try packageCode("Sources/AlertAudio/AlertPlayer.swift")
        let resolve = try body(of: "func resolve(_ name: String, ruleGainDB: Double) throws -> ResolvedSound {", in: player)
        let lock = try position(of: "SoundInstall.whileTheFolderIsUntouched {", in: resolve)
        let after = try position(of: "let buffer: AVAudioPCMBuffer", in: resolve)
        let locked = String(resolve[lock..<after])
        XCTAssertTrue(locked.contains("library.url(for: name)"), "the lookup")
        XCTAssertTrue(locked.contains("try open(url, as: displayName)"), "and the opening of the file")
        for read in ["load(", "decode(", "peak(", "AVAudioPCMBuffer("] {
            XCTAssertFalse(locked.contains(read), "\(read) is not done under the lock")
        }
        XCTAssertTrue(resolve[after...].contains("try load(file, from: url, as: displayName)"), "the read is after it")

        let store = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        let open = try body(of: "public func open(_ name: String) -> Result<Opened, SoundOpenFailure> {", in: store)
        XCTAssertLessThan(try position(of: "SoundInstall.whileTheFolderIsUntouched({ lookUpAndOpen(name) })", in: open),
                          try position(of: "held.handle.readToEnd()", in: open), "the read of the bytes is after the lock")
        let lookUp = try body(of: "private func lookUpAndOpen(_ name: String) -> Result<Held, SoundOpenFailure> {", in: store)
        XCTAssertTrue(lookUp.contains("library.url(for: name)") && lookUp.contains("FileHandle(forReadingFrom: file)")
                      && lookUp.contains("SoundDecoding.open(file)"))
        for read in ["readToEnd", "Data(contentsOf", "SoundDecoding.decode", "SoundDecoding.samples"] {
            XCTAssertFalse(lookUp.contains(read), "\(read) is not done under the lock")
        }
    }

    func testTheWordsOfThePlayersFailuresAreMadeFromTheDecodingsFailuresAndNotChanged() throws {
        let player = try packageCode("Sources/AlertAudio/AlertPlayer.swift")
        let load = try body(of: "private func load(_ file: AVAudioFile, from url: URL, as name: String) throws -> (buffer: AVAudioPCMBuffer, peak: Float) {",
                            in: player)
        XCTAssertTrue(load.contains("catch SoundDecoding.Failure.tooLong {"))
        XCTAssertTrue(load.contains("throw Failure.tooLong(name)"))
        XCTAssertTrue(load.contains("catch SoundDecoding.Failure.unreadable(let reason) {"))
        XCTAssertTrue(load.contains("throw Failure.unreadable(sound: name, reason: reason)"))
    }

    func testASavedSoundIsGivenItsNameBySoundInstallAndByNothingElseInTheStore() throws {
        let store = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        XCTAssertEqual(count("installer.install(stagedSound, as: name, replacing: replacing)", in: store), 1)
        XCTAssertEqual(count("installer.move = move", in: store), 1, "the seam a test makes fail is the one the rename goes through")
        XCTAssertEqual(count(".moveItem(", in: store), 2,
                       "the seam's own default and the sweep's move of the edits of a sound that has gone out of sight: no sound is set aside, named or put back here")
        XCTAssertEqual(count("files.moveItem(at: entry, to: hidden)", in: store), 1, "and that one is of an entry of `.edits`, under a name the sweep deletes")
        XCTAssertEqual(count("try move(staged, target)", in: store), 1, "and the recipe goes in through the seam too")
        XCTAssertEqual(count("recoverSetAsideSounds()", in: store), 1)
    }

    func testWhatIsWrittenIsCheckedAsAnAddedSoundIsBeforeItHasANameAndTheRecipeComesLast() throws {
        let store = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        let save = try body(of: "public func save(_ recipe: SoundRecipe, of opened: Opened, as name: String, replacing: Bool) -> Result<Saved, SoundSaveFailure> {",
                            in: store)
        let steps = ["try Self.write(rendered, to: stagedSound)", "try SoundImport.check(stagedSound)",
                     "installer.install(stagedSound, as: name, replacing: replacing)", "guard keepRecipe(stagedRecipe, in: sidecar, source: recipe.source.name)"]
        var last = save.startIndex
        for step in steps {
            let at = try position(of: step, in: save)
            XCTAssertGreaterThan(at, last, "\(step) is out of order")
            last = at
        }
        XCTAssertTrue(save.contains("SoundInstall.renderingPrefix"), "staged under the names the sweep knows")
        XCTAssertTrue(save.contains("SoundInstall.recipePrefix"))
    }

    func testTheStoreAndTheDecodingBelongToNoActorSoTheEditorCanCallThemFromATaskOfItsOwn() throws {
        for file in ["SoundEditStore", "SoundDecoding"] {
            let code = try packageCode("Sources/AlertAudio/\(file).swift")
            XCTAssertFalse(code.contains("@MainActor"), file)
            XCTAssertFalse(code.contains("MainActor.run"), file)
        }
    }

    func testTheSweepOfSidecarsIsMadeWhereTheStagedLeavingsAreSweptWhenASoundIsAddedAndWhenOneIsSaved() throws {
        let call = "SoundEditStore.removeOrphanedSidecars(library: library)"
        let importer = try packageCode("Sources/AlertAudio/SoundImport.swift")
        XCTAssertEqual(count(call, in: importer), 1)
        XCTAssertLessThan(try position(of: "Self.removeStaleStagedCopies(in: folder)", in: importer),
                          try position(of: call, in: importer), "beside it")
        let store = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        XCTAssertEqual(count("Self.removeOrphanedSidecars(library: library)", in: store), 1)
        XCTAssertEqual(count("SoundInstall.removeStaleStagedCopies(in: folder)", in: store), 1)
    }

    func testTheFolderOfEditsIsRemovedByAskingTheFolderToGoAndNotByLookingAtItFirst() throws {
        let store = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        let removal = try body(of: "static func removeEditsFolderIfEmpty(in sounds: URL, beforeRemoving: () -> Void = {}) {", in: store)
        XCTAssertTrue(removal.contains("_ = rmdir(edits.path)"), "which fails for a folder that has anything in it, whenever it is asked")
        for look in ["contentsOfDirectory", "removeItem"] {
            XCTAssertFalse(removal.contains(look), "\(look): a sidecar made between a look and a removal would go with the folder")
        }
        XCTAssertEqual(count("removeEditsFolderIfEmpty(in:", in: store), 3, "the three places that ask")
    }

    func testNoWordTheWindowShowsIsWrittenInTheStore() throws {
        let store = try packageCode("Sources/AlertAudio/SoundEditStore.swift")
        for words in ["could not be added", "The sound could not", "Add Sound"] {
            XCTAssertFalse(store.contains(words), words)
        }
    }
}
