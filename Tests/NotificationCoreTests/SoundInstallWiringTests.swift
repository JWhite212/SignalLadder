import XCTest
@testable import NotificationCore

/// `SoundImport` is read as text, since what has to hold of it is where the
/// step that can lose a sound lives: in `SoundInstall`, once, so that adding a
/// sound and saving an edited one cannot differ in how they set a sound aside
/// or put it back.
final class SoundInstallWiringTests: XCTestCase {
    func testSoundImportInstallsThroughSoundInstallAndHasNoRenamingOfItsOwn() throws {
        let importer = try packageCode("Sources/AlertAudio/SoundImport.swift")
        let install = try body(of: "public func install(_ staging: Staging, replacing: Bool = false) -> Result<String, Refusal> {",
                               in: importer)
        XCTAssertTrue(install.contains("var installer = SoundInstall(library: library)"))
        XCTAssertTrue(install.contains("installer.move = move"), "its move seam is the one the rename is made through")
        XCTAssertTrue(install.contains("return installer.install(staged.file, as: staged.name, replacing: replacing)"))
        XCTAssertEqual(count(".moveItem(", in: importer), 1, "only the seam's default: no sound is set aside, named or put back here")
        XCTAssertEqual(count("contentsOfDirectory(", in: importer), 0, "and no look at the folder for one left set aside")

        let recover = try body(of: "public func recoverSetAsideSounds() -> [String] {", in: importer)
        XCTAssertEqual(trimmed(recover), "SoundInstall(library: library).recoverSetAsideSounds()")
    }

    func testTheOneInstallIsWhereASoundIsSetAsideAndPutBack() throws {
        let installer = try packageCode("Sources/AlertAudio/SoundInstall.swift")
        XCTAssertEqual(count("asideName(for: old.lastPathComponent", in: installer), 2, "asked of every sound, then set aside")
        XCTAssertEqual(count("public func recoverSetAsideSounds() -> [String] {", in: installer), 1)
    }

    func testASoundDoneWithIsDeletedWhereItIsJudgedAndNotAfterTheLockIsLetGo() throws {
        let installer = try packageCode("Sources/AlertAudio/SoundInstall.swift")
        XCTAssertEqual(count("toDelete", in: installer), 0, "nothing is kept to be deleted once the lock is let go")
        XCTAssertEqual(count("remove(aside.hidden)", in: installer), 1, "a set-aside sound of a replace that was finished, as recovery judges it")
        XCTAssertEqual(count("remove(staged)", in: installer), 1, "a staged copy of one that was not")
        XCTAssertEqual(count("for pair in aside { remove(pair.hidden) }", in: installer), 1, "the sounds a replace has just set aside")
        let install = try body(of: "public func install(_ staged: URL, as name: String, replacing: Bool) -> Result<String, SoundImport.Refusal> {",
                               in: installer)
        XCTAssertFalse(install.contains("remove("), "and so none of it is made by the caller of the lock")
        let recover = try body(of: "public func recoverSetAsideSounds() -> [String] {", in: installer)
        XCTAssertEqual(trimmed(recover), "Self.whileTheFolderIsUntouched { recoverWhileUntouched() }")
    }

    func testRecoveryListsTheFolderForTheSoundsOnlyWhenSomethingIsSetAside() throws {
        let installer = try packageCode("Sources/AlertAudio/SoundInstall.swift")
        let recover = try body(of: "private func recoverWhileUntouched() -> [String] {", in: installer)
        XCTAssertEqual(count("library.customFiles()", in: recover), 1, "one listing of the sounds for all the attempts")
        XCTAssertTrue(recover.contains("let sounds = asides.isEmpty ? [] : library.customFiles()"),
                      "and none when no sound is set aside, as every look at the folder pays for it under the lock")
    }
}
