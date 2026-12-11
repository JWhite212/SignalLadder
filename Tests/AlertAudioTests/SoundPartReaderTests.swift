import AVFoundation
import XCTest
@testable import AlertAudio
import NotificationCore

/// Reading a sound to be a part of a joined sound (sound editor phase 2 plan, Task 7), against real folders and real
/// audio files: what comes back is what an alert of the sound would play, a sound that is gone, too long or not audio
/// is refused, and nothing is written whatever happens.
final class SoundPartReaderTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("SoundPartReaderTests-\(UUID().uuidString)")
        for folder in ["system", "custom"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private var library: SoundLibrary {
        SoundLibrary(systemDirectory: root.appendingPathComponent("system"), customDirectory: root.appendingPathComponent("custom"))
    }

    private var reader: SoundPartReader { SoundPartReader(library: library) }

    /// Every file under the test's folders with its bytes, the hidden ones included.
    private func everything() throws -> [String: Data] {
        var found: [String: Data] = [:]
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!
        for case let url as URL in files where !url.hasDirectoryPath {
            found[url.path.replacingOccurrences(of: root.path, with: "")] = try Data(contentsOf: url)
        }
        return found
    }

    func testASoundOfTheUsersIsReadAsAnAlertOfItWouldBePlayed() throws {
        let url = try TestAudio.write(root.appendingPathComponent("custom/Pager.wav"), seconds: 0.4)
        let samples = try reader.read("Pager").get()
        XCTAssertEqual(samples, try SoundDecoding.samples(of: url, maximumSeconds: AlertPlayer.maximumSeconds))
        XCTAssertEqual(samples.channelCount, 2, "48 kHz stereo, whatever the file is")
        XCTAssertEqual(samples.duration, 0.4, accuracy: 0.02)
    }

    func testAMacOSSoundIsReadTooAndTheUsersOwnOfTheNameIsTheOneARuleWouldPlay() throws {
        try TestAudio.write(root.appendingPathComponent("system/Glass.aiff"), seconds: 0.3)
        XCTAssertEqual(try reader.read("glass").get().duration, 0.3, accuracy: 0.02, "by the name a rule would give, in any case")
        try TestAudio.write(root.appendingPathComponent("custom/Glass.wav"), seconds: 0.6)
        XCTAssertEqual(try reader.read("Glass").get().duration, 0.6, accuracy: 0.02)
    }

    func testASoundThatIsNotThereIsGone() {
        XCTAssertEqual(reader.read("Nothing"), .failure(.gone))
    }

    func testASoundLongerThanAnAlertMayBeIsRefused() throws {
        try TestAudio.write(root.appendingPathComponent("custom/Long.wav"), seconds: AlertPlayer.maximumSeconds + 1)
        XCTAssertEqual(reader.read("Long"), .failure(.tooLong))
    }

    func testAFileThatIsNotAudioIsUnreadableWithAReason() throws {
        try Data("not audio".utf8).write(to: root.appendingPathComponent("custom/Bad.wav"))
        guard case .failure(.unreadable(let reason)) = reader.read("Bad") else { return XCTFail("\(reader.read("Bad"))") }
        XCTAssertFalse(reason.isEmpty)
    }

    func testNothingIsWrittenWhateverIsRead() throws {
        try TestAudio.write(root.appendingPathComponent("custom/Pager.wav"), seconds: 0.4)
        try TestAudio.write(root.appendingPathComponent("system/Glass.aiff"), seconds: 0.3)
        try TestAudio.write(root.appendingPathComponent("custom/Long.wav"), seconds: AlertPlayer.maximumSeconds + 1)
        try Data("not audio".utf8).write(to: root.appendingPathComponent("custom/Bad.wav"))
        let before = try everything()
        for name in ["Pager", "Glass", "Long", "Bad", "Nothing"] { _ = reader.read(name) }
        XCTAssertEqual(try everything(), before, "every file is the bytes it was, and there is no new one")
    }

    func testAFolderThatIsNotThereIsNotMadeByARead() {
        let none = SoundLibrary(systemDirectory: root.appendingPathComponent("system"),
                                customDirectory: root.appendingPathComponent("absent"))
        XCTAssertEqual(SoundPartReader(library: none).read("Pager"), .failure(.gone))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("absent").path))
    }

    func testItCanBeCalledOffTheMainActorAndWhatItReadsJoins() async throws {
        try TestAudio.write(root.appendingPathComponent("custom/Pager.wav"), seconds: 0.4)
        let reader = reader
        let samples = try await Task.detached { try reader.read("Pager").get() }.value
        let pattern = PulseDesign.steadyBeeps.render()
        let joined = try SoundJoin.join([.audio(pattern), .silence(frames: 4800), .audio(samples)]).get()
        XCTAssertEqual(joined.frameCount, pattern.frameCount + 4800 + samples.frameCount)
    }
}
