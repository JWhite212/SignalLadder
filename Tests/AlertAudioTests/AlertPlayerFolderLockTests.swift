import AVFoundation
import XCTest
@testable import AlertAudio

/// An alert looks a sound up in the sounds folder, and a save that replaces a sound renames it away and then renames
/// the new one into its place. Between the two renames nothing has the sound's name, so an alert that arrived then
/// found no sound and played nothing. The alert looks under the folder's lock, as the renames are made under it, so
/// it waits the few renames out and finds the new sound. It opens the sound's file under the lock too, and reads it
/// after, so that what a thread waits for is the renames and not a sound being read.
@MainActor
final class AlertPlayerFolderLockTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("AlertPlayerFolderLockTests-\(UUID().uuidString)")
        for folder in ["system", "custom"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private var custom: URL { root.appendingPathComponent("custom") }

    private var library: SoundLibrary {
        SoundLibrary(systemDirectory: root.appendingPathComponent("system"), customDirectory: custom)
    }

    private func player() -> AlertPlayer {
        AlertPlayer(library: library, readOutput: { OutputState(muted: false, volume: 0.5) }, mode: .offline)
    }

    /// The old sound is 0.1 s and the one that replaces it 0.2 s, so which one was found is what its length says.
    private func startReplacing(holding held: HeldRename) throws -> DispatchGroup {
        try TestAudio.write(custom.appendingPathComponent("Alarm.wav"), seconds: 0.1)
        let staged = try TestAudio.write(
            custom.appendingPathComponent("\(SoundInstall.renderingPrefix)\(UUID().uuidString).wav"), seconds: 0.2)
        var installer = SoundInstall(library: library)
        installer.move = held.move
        nonisolated(unsafe) let installing = installer
        let installed = DispatchGroup()
        DispatchQueue.global().async(group: installed) { _ = installing.install(staged, as: "Alarm", replacing: true) }
        XCTAssertTrue(held.waitUntilHeld(), "the rename was never reached")
        return installed
    }

    func testAnAlertThatArrivesBetweenTheRenamesOfAReplaceWaitsForThemAndFindsTheNewSound() throws {
        let held = HeldRename()
        let installed = try startReplacing(holding: held)
        XCTAssertNil(library.url(for: "Alarm"), "the gap is there: the old sound is set aside and the new one has no name yet")

        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { held.letGo() }
        let started = Date()
        let sound = try player().resolve("Alarm", ruleGainDB: 0)
        let waited = Date().timeIntervalSince(started)
        installed.wait()

        XCTAssertGreaterThanOrEqual(waited, 0.25, "it waited for the second rename")
        XCTAssertEqual(sound.displayName, "Alarm")
        XCTAssertEqual(Double(sound.buffer.frameLength), 0.2 * 48_000, accuracy: 200, "the sound that replaced the old one")
    }

    func testPreparingASoundWaitsForAReplaceAsPlayingDoes() throws {
        let held = HeldRename()
        let installed = try startReplacing(holding: held)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { held.letGo() }
        XCTAssertNoThrow(try player().prepare(sound: "Alarm"))
        installed.wait()
    }

    func testASoundThatIsNotThereIsStillSaidNotToBeThere() {
        XCTAssertThrowsError(try player().resolve("Nothing", ruleGainDB: 0)) {
            XCTAssertEqual($0 as? AlertPlayer.Failure, .soundNotFound("Nothing"))
        }
    }

    /// The lock is taken again by the thread that holds it, as giving a name does to finish a stopped replace. Asked with
    /// `try`, which a lock that is not recursive answers no, so that one that waited on itself fails this and does not
    /// stop the run, which a thread left holding the lock for good would; and only then is an alert resolved by a thread
    /// that holds it, as the main actor, which would then be the one that waited forever.
    func testAThreadThatAlreadyHoldsTheLockMayTakeItAgainAndAnAlertItResolvesDoesNotWaitOnItself() throws {
        let tookItAgain = SoundInstall.whileTheFolderIsUntouched { () -> Bool in
            guard SoundInstall.folderLock.try() else { return false }
            SoundInstall.folderLock.unlock()
            return true
        }
        guard tookItAgain else { return XCTFail("a thread that held the lock could not take it again") }

        try TestAudio.write(custom.appendingPathComponent("Alarm.wav"), seconds: 0.1)
        let p = player()
        let sound = try SoundInstall.whileTheFolderIsUntouched { try p.resolve("Alarm", ruleGainDB: 0) }
        XCTAssertEqual(sound.displayName, "Alarm")
    }

    // MARK: - What the lock is not held for

    /// Whether another thread can take the lock now, asked from the thread that is in the middle of something. The
    /// other thread takes it and says so, and this one waits for that with a limit, so that a lock that is held
    /// fails the test after the limit and does not stop it.
    private func lockCanBeTakenByAnotherThread() -> Bool {
        let taken = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { SoundInstall.whileTheFolderIsUntouched { _ = taken.signal() } }
        return taken.wait(timeout: .now() + HeldRename.patience) == .success
    }

    func testAThreadThatNeedsTheLockIsNotKeptWaitingByASoundBeingRead() throws {
        try TestAudio.write(custom.appendingPathComponent("Alarm.wav"), seconds: 0.1)
        let p = player()
        var tookItWhileReading: Bool?
        p.decode = { [self] file in
            tookItWhileReading = lockCanBeTakenByAnotherThread()
            return try SoundDecoding.decode(file, maximumSeconds: AlertPlayer.maximumSeconds)
        }
        let sound = try p.resolve("Alarm", ruleGainDB: 0)
        XCTAssertEqual(tookItWhileReading, true, "the sound was read with the lock let go")
        XCTAssertEqual(sound.displayName, "Alarm")
    }

    func testASoundThatIsRenamedAwayAfterItIsOpenedIsStillReadAsItWas() throws {
        let file = try TestAudio.write(custom.appendingPathComponent("Alarm.wav"), seconds: 0.1)
        let p = player()
        p.decode = { [custom] opened in
            // What a replace does in the moment between a lookup and a read, with nothing to stop it now.
            try FileManager.default.moveItem(at: file, to: custom.appendingPathComponent(".gone.wav"))
            try TestAudio.write(custom.appendingPathComponent("Alarm.wav"), seconds: 0.4)
            return try SoundDecoding.decode(opened, maximumSeconds: AlertPlayer.maximumSeconds)
        }
        let sound = try p.resolve("Alarm", ruleGainDB: 0)
        XCTAssertEqual(Double(sound.buffer.frameLength), 0.1 * 48_000, accuracy: 200, "the sound that was opened, which is the one that was looked up")
    }

    func testASoundThatIsAlreadyDecodedIsNotOpenedAgain() throws {
        let file = try TestAudio.write(custom.appendingPathComponent("Alarm.wav"), seconds: 0.1)
        let p = player()
        _ = try p.resolve("Alarm", ruleGainDB: 0)
        // A file that cannot be opened: found, as the lookup only lists the folder, and not opened if the cache has it.
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }
        p.decode = { _ in XCTFail("it was decoded again"); throw CocoaError(.fileReadUnknown) }
        XCTAssertEqual(try p.resolve("Alarm", ruleGainDB: 0).displayName, "Alarm")
    }

    func testASoundThatCannotBeOpenedIsSaidNotToBeReadableInThePlayersWords() throws {
        let file = try TestAudio.write(custom.appendingPathComponent("Alarm.wav"), seconds: 0.1)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }
        XCTAssertThrowsError(try player().resolve("Alarm", ruleGainDB: 0)) {
            guard case .unreadable(let sound, _)? = $0 as? AlertPlayer.Failure else { return XCTFail("\($0)") }
            XCTAssertEqual(sound, "Alarm")
        }
    }
}
