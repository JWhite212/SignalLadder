import AVFoundation
import XCTest
@testable import AlertAudio
import NotificationCore

/// Making a sound from samples (sound editor phase 2 plan, Task 3), against a real folder and real audio files.
/// What is held is what can cost a user a sound or leave something in their folder: a make never replaces a sound,
/// a name that is taken or a sound that cannot be heard is refused with the folder as it was, whatever fails leaves
/// no hidden file, and nothing is written but the sound.
final class SoundMakerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("SoundMakerTests-\(UUID().uuidString)")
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

    private var maker: SoundMaker { SoundMaker(library: library) }

    /// Half a second of a pulse pattern, which is a sound that can be heard.
    private var pattern: SampleBuffer {
        PulseDesign(pitchHz: 880, pulseSeconds: 0.15, gapSeconds: 0.1, count: 2).render()
    }

    /// Every name in the sounds folder, the hidden ones included.
    private func listing() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: custom.path)) ?? []).sorted()
    }

    private func bytes(_ name: String) throws -> Data {
        try Data(contentsOf: custom.appendingPathComponent(name))
    }

    @discardableResult
    private func tone(_ path: String, seconds: Double = 0.3) throws -> URL {
        try TestAudio.write(root.appendingPathComponent(path), seconds: seconds)
    }

    private func decoded(_ name: String) throws -> (samples: [[Float]], rate: Double) {
        let file = try AVAudioFile(forReading: custom.appendingPathComponent(name))
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let channels = (0..<Int(buffer.format.channelCount)).map {
            Array(UnsafeBufferPointer(start: buffer.floatChannelData![$0], count: Int(buffer.frameLength)))
        }
        return (channels, file.processingFormat.sampleRate)
    }

    // MARK: - What is made

    func testAMakeListsExactlyTheNameAndTheFileIsTheSamplesGiven() throws {
        let samples = pattern
        XCTAssertEqual(maker.make(samples: samples, as: "Night Pager"), .success("Night Pager"))
        XCTAssertEqual(listing(), ["Night Pager.wav"], "the sound, and no hidden file, no folder of edits and nothing else")
        XCTAssertEqual(library.customSoundNames, ["Night Pager"])
        let made = try decoded("Night Pager.wav")
        XCTAssertEqual(made.rate, 48_000)
        XCTAssertEqual(made.samples, samples.channels, "every sample as it was given, in both channels")
        XCTAssertEqual(made.samples.count, 2)
    }

    func testAMakeInAFolderThatIsNotThereMakesItAndNothingElse() throws {
        try FileManager.default.removeItem(at: custom)
        XCTAssertEqual(maker.make(samples: pattern, as: "Pager"), .success("Pager"))
        XCTAssertEqual(listing(), ["Pager.wav"])
    }

    func testAMakeKeepsNoRecipeAndNoSourceAndMakesNoFolderOfEdits() throws {
        XCTAssertEqual(maker.make(samples: pattern, as: "Pager"), .success("Pager"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: custom.appendingPathComponent(".edits").path))
        // Opened in the editor, it is a sound that has no edits, as any sound the editor did not make.
        guard case .success(let opened) = SoundEditStore(library: library).open("Pager") else { return XCTFail("it did not open") }
        XCTAssertFalse(opened.hasEdits)
        XCTAssertEqual(listing(), ["Pager.wav"], "and opening it wrote nothing")
    }

    // MARK: - A make never replaces

    func testANameASoundOfTheUsersHasInAnyCaseIsRefusedAndThatSoundIsTheSameBytes() throws {
        try tone("custom/Alarm.wav")
        let before = try bytes("Alarm.wav")
        for name in ["Alarm", "alarm", "ALARM", "aLaRm"] {
            XCTAssertEqual(maker.make(samples: pattern, as: name), .failure(.alreadyExists("Alarm")), name)
            XCTAssertEqual(listing(), ["Alarm.wav"], "nothing left under any name, hidden or not: \(name)")
            XCTAssertEqual(try bytes("Alarm.wav"), before, "the sound it was refused for is as it was: \(name)")
        }
    }

    func testANameASoundOfAnotherTypeHasIsRefusedToo() throws {
        try Data("not a wav".utf8).write(to: custom.appendingPathComponent("Alarm.mp3"))
        XCTAssertEqual(maker.make(samples: pattern, as: "Alarm"), .failure(.alreadyExists("Alarm")))
        XCTAssertEqual(listing(), ["Alarm.mp3"])
    }

    func testAMacOSSoundsNameIsRefusedInAnyCaseAndNothingIsWritten() throws {
        try tone("system/Glass.aiff")
        for name in ["Glass", "glass", "GLASS"] {
            XCTAssertEqual(maker.make(samples: pattern, as: name), .failure(.systemSound("Glass")), name)
        }
        XCTAssertEqual(listing(), [])
    }

    func testARefusedMakeInAFolderThatIsNotThereDoesNotMakeIt() throws {
        try tone("system/Glass.aiff")
        try FileManager.default.removeItem(at: custom)
        XCTAssertEqual(maker.make(samples: pattern, as: "Glass"), .failure(.systemSound("Glass")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: custom.path))
    }

    func testASoundAddedUnderTheNameAfterTheFirstLookIsRefusedAndNotWrittenOver() throws {
        let arrival = custom.appendingPathComponent("Alarm.wav")
        var arrived = Data()
        var racing = maker
        racing.beforeTheInstall = { [root] in
            // Added by something else in the moment between the make's look at the names and its install.
            _ = try? TestAudio.write(root!.appendingPathComponent("custom/Alarm.wav"), seconds: 0.4)
            arrived = (try? Data(contentsOf: arrival)) ?? Data()
        }
        XCTAssertEqual(racing.make(samples: pattern, as: "alarm"), .failure(.alreadyExists("Alarm")))
        XCTAssertFalse(arrived.isEmpty)
        XCTAssertEqual(try Data(contentsOf: arrival), arrived, "the sound that arrived is the one that is kept")
        XCTAssertEqual(listing(), ["Alarm.wav"], "and the staged sound went with the refusal")
    }

    func testTheInstallItselfRefusesATakenNameWhateverTheFirstLookSaw() throws {
        // What `make` does after its own look: one call to the install, which does not replace.
        try tone("custom/Alarm.wav")
        let before = try bytes("Alarm.wav")
        let staged = custom.appendingPathComponent("\(SoundInstall.renderingPrefix)\(UUID().uuidString).wav")
        try SoundEditStore.write(pattern, to: staged)
        XCTAssertEqual(SoundInstall(library: library).install(staged, as: "alarm", replacing: false),
                       .failure(.alreadyExists("Alarm")))
        XCTAssertEqual(listing(), ["Alarm.wav"], "its staged file went with the refusal")
        XCTAssertEqual(try bytes("Alarm.wav"), before)
    }

    // MARK: - What cannot be made

    func testABadNameASilentBufferAndOneOverThirtySecondsAreRefusedAndTheFolderIsEmpty() throws {
        for name in ["", " Pager", "Pager ", ".Pager", "a/b", "a:b", "a\\b", "line\nbreak", String(repeating: "x", count: 101)] {
            XCTAssertEqual(maker.make(samples: pattern, as: name), .failure(.badName), "\(name.debugDescription)")
        }
        XCTAssertEqual(listing(), [])

        XCTAssertEqual(maker.make(samples: .silence(frames: 48_000), as: "Quiet"), .failure(.silent))
        XCTAssertEqual(listing(), [], "a silent sound is staged, found silent by the check an added sound meets, and removed")
        XCTAssertEqual(maker.make(samples: .silence(frames: 0), as: "Nothing"), .failure(.silent))
        XCTAssertEqual(listing(), [])

        let long = SampleBuffer(channels: Array(repeating: (0..<(30 * 48_000 + 4_800)).map { 0.5 * sin(Float($0) * 0.1) }, count: 2))!
        XCTAssertEqual(maker.make(samples: long, as: "Long"), .failure(.tooLong))
        XCTAssertEqual(listing(), [], "refused for its length before anything is staged")
        // Asked before anything is written: the folder is not so much as made for a sound that is too long.
        try FileManager.default.removeItem(at: custom)
        XCTAssertEqual(maker.make(samples: long, as: "Long"), .failure(.tooLong))
        XCTAssertFalse(FileManager.default.fileExists(atPath: custom.path), "nothing of a sound over the limit is written")
        try FileManager.default.createDirectory(at: custom, withIntermediateDirectories: true)

        let exactly = SampleBuffer(channels: Array(repeating: (0..<(30 * 48_000)).map { 0.5 * sin(Float($0) * 0.1) }, count: 2))!
        XCTAssertEqual(maker.make(samples: exactly, as: "Thirty"), .success("Thirty"), "thirty seconds is the limit and is allowed")
    }

    func testASampleThatIsNotANumberOrIsInfiniteIsRefusedWhereverItIsAndNothingIsWritten() throws {
        // The check an added sound meets takes the loudest sample with `max`, which passes over a NaN, so one NaN
        // among samples that can be heard would be kept in a sound that pages someone.
        for bad in [Float.nan, .infinity, -.infinity] {
            var channels = pattern.channels
            channels[1][100] = bad
            let samples = SampleBuffer(channels: channels)!
            XCTAssertEqual(maker.make(samples: samples, as: "Pager"), .failure(.silent), "\(bad)")
            XCTAssertEqual(listing(), [], "refused before anything is written, so nothing is left to take back")
        }
        XCTAssertEqual(maker.make(samples: pattern, as: "Pager"), .success("Pager"), "the name was never taken")
    }

    func testANameThatIsTooManyBytesToBeSavedIsRefusedAsSavingRefusesIt() throws {
        let tooLong = String(repeating: "é", count: SoundInstall.longestNameBytes)
        XCTAssertFalse(SoundInstall.isSafeToSave(name: tooLong))
        XCTAssertEqual(maker.make(samples: pattern, as: tooLong), .failure(.badName))
        XCTAssertEqual(listing(), [])
    }

    func testAMoveMadeToFailLeavesNoStagedFileAndNoSound() throws {
        var failing = maker
        var moved: [String] = []
        failing.move = { from, _ in
            moved.append(from.lastPathComponent)
            throw CocoaError(.fileWriteNoPermission)
        }
        guard case .failure(.couldNotWrite(let reason)) = failing.make(samples: pattern, as: "Pager") else {
            return XCTFail("a rename that failed was not a failure to write")
        }
        XCTAssertFalse((reason ?? "").isEmpty)
        XCTAssertEqual(moved.count, 1, "the one rename that was tried")
        XCTAssertTrue(moved[0].hasPrefix(SoundInstall.renderingPrefix), "and it was the staged sound's")
        XCTAssertEqual(listing(), [], "no staged file, no sound, no folder of edits")
    }

    func testAFolderThatCannotBeWrittenToIsAFailureAndLeavesNothing() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: custom.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: custom.path) }
        guard case .failure(.couldNotWrite) = maker.make(samples: pattern, as: "Pager") else {
            return XCTFail("a folder that cannot be written to was not a failure to write")
        }
        XCTAssertEqual(listing(), [])
    }

    // MARK: - What a crash left, and what a stop left

    func testAStagedSoundACrashLeftIsSweptOnceOldAndOneThatMayBeUnderWayIsNot() throws {
        let old = Date().addingTimeInterval(-SoundInstall.staleAfter * 10)
        let stale = try tone("custom/\(SoundInstall.renderingPrefix)11111111-2222-3333-4444-555555555555.wav")
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: stale.path)
        let underWay = try tone("custom/\(SoundInstall.renderingPrefix)66666666-7777-8888-9999-000000000000.wav")
        XCTAssertEqual(maker.make(samples: pattern, as: "Pager"), .success("Pager"))
        XCTAssertEqual(listing(), [underWay.lastPathComponent, "Pager.wav"].sorted(),
                       "the old leaving went with the make, and one that may be a save under way did not")
    }

    func testAStoppedReplaceIsFinishedBeforeTheNameIsAskedAbout() throws {
        try tone("custom/Alarm.wav")
        let before = try bytes("Alarm.wav")
        let attempt = "11111111-2222-3333-4444-555555555555"
        try FileManager.default.moveItem(
            at: custom.appendingPathComponent("Alarm.wav"),
            to: custom.appendingPathComponent(SoundInstall.asideName(for: "Alarm.wav", attempt: attempt, newType: "wav")))
        try tone("custom/\(SoundInstall.renderingPrefix)\(attempt).wav")
        XCTAssertEqual(maker.make(samples: pattern, as: "alarm"), .failure(.alreadyExists("Alarm")),
                       "it is put back first, so its name is taken and it is not made over")
        XCTAssertEqual(listing(), ["Alarm.wav"])
        XCTAssertEqual(try bytes("Alarm.wav"), before)
    }

    func testAMakeNextToAStoppedReplaceOfAnotherSoundFinishesThatReplaceToo() throws {
        try tone("custom/Alarm.wav")
        let attempt = "11111111-2222-3333-4444-555555555555"
        try FileManager.default.moveItem(
            at: custom.appendingPathComponent("Alarm.wav"),
            to: custom.appendingPathComponent(SoundInstall.asideName(for: "Alarm.wav", attempt: attempt, newType: "wav")))
        try tone("custom/\(SoundInstall.renderingPrefix)\(attempt).wav")
        XCTAssertEqual(maker.make(samples: pattern, as: "Pager"), .success("Pager"))
        XCTAssertEqual(listing(), ["Alarm.wav", "Pager.wav"], "the sound that was set aside is back, and its staged copy is gone")
    }

    func testTheEditsOfASoundThatHasGoneAreSweptAsAnAddSweepsThemAndNothingIsMadeInTheirFolder() throws {
        let gone = custom.appendingPathComponent(".edits/Gone.edit")
        try FileManager.default.createDirectory(at: gone, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: gone.appendingPathComponent("recipe.json"))
        let old = Date().addingTimeInterval(-SoundInstall.staleAfter * 10)
        for url in [gone.appendingPathComponent("recipe.json"), gone] {
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
        }
        XCTAssertEqual(maker.make(samples: pattern, as: "Pager"), .success("Pager"))
        XCTAssertEqual(listing(), ["Pager.wav"], "the old edits of a sound that is not there went, and the folder that held them")
    }

    func testNoFolderOfEditsExistsAfterAnyOfThese() throws {
        try tone("system/Glass.aiff")
        try tone("custom/Taken.wav")
        var failing = maker
        failing.move = { _, _ in throw CocoaError(.fileWriteNoPermission) }
        _ = maker.make(samples: pattern, as: "Pager")
        _ = maker.make(samples: pattern, as: "taken")
        _ = maker.make(samples: pattern, as: "glass")
        _ = maker.make(samples: pattern, as: "")
        _ = maker.make(samples: .silence(frames: 4_800), as: "Quiet")
        _ = failing.make(samples: pattern, as: "Other")
        XCTAssertFalse(FileManager.default.fileExists(atPath: custom.appendingPathComponent(".edits").path))
        XCTAssertEqual(listing(), ["Pager.wav", "Taken.wav"])
    }
}
