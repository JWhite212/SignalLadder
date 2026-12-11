import AVFoundation
import XCTest
@testable import AlertAudio
import NotificationCore

/// A word spoken into samples by the player (sound editor phase 2 plan, Ruling 13 and Task 8): what a voice speaks in
/// brought to what every sound is, and a word refused while an alert plays or when its voice is not installed. A real
/// word spoken by a real voice is in `SpeechSynthesisTests`, with the other tests that need one. Nothing reaches a
/// speaker: the player is offline.
@MainActor
final class SoundWordRenderTests: XCTestCase {
    private func player() -> AlertPlayer {
        AlertPlayer(library: SoundLibrary(customDirectory: FileManager.default.temporaryDirectory
                        .appendingPathComponent("SoundWordRenderTests-\(UUID().uuidString)")),
                    readOutput: { OutputState(muted: false, volume: 0.5) }, mode: .offline)
    }

    // MARK: - What a voice speaks in, as what a sound is

    func testOneChannelAtTheRateAVoiceSpeaksAtBecomesBothChannelsAtTheRateOfEverySound() throws {
        let rate = AlertPlayer.speechFormat.sampleRate
        let mono = (0..<Int(rate / 2)).map { Float(0.5 * sin(2 * Double.pi * 440 * Double($0) / rate)) }
        let samples = try SoundDecoding.samples(mono: mono, in: AlertPlayer.speechFormat)
        XCTAssertEqual(samples.channelCount, 2)
        XCTAssertEqual(samples.channels[0], samples.channels[1], "the one channel is in both")
        XCTAssertEqual(Double(samples.frameCount), 0.5 * Double(SampleBuffer.sampleRate), accuracy: 480, "half a second still")
        XCTAssertEqual(samples.peak, 0.5, accuracy: 0.05)
    }

    func testNoSamplesAndSamplesOfMoreThanOneChannelAreNotConverted() {
        XCTAssertThrowsError(try SoundDecoding.samples(mono: [], in: AlertPlayer.speechFormat))
        XCTAssertThrowsError(try SoundDecoding.samples(mono: [0.1, 0.2], in: SoundDecoding.format))
    }

    // MARK: - Refused

    func testAWordIsRefusedWhileAnAlertPlaysWhateverTheVoice() async throws {
        let p = player()
        try p.play(sound: "Glass", ruleGainDB: 0)
        let alert = p.generation
        let spoken = await p.renderWord("database", voiceIdentifier: "com.example.no-such-voice")
        XCTAssertEqual(spoken, .failure(.alertPlaying))
        XCTAssertEqual(p.generation, alert, "nothing was done to the alert")
        XCTAssertTrue(p.isPlayingAlert)
    }

    func testAVoiceThatIsNotInstalledSpeaksNoWord() async {
        let spoken = await player().renderWord("database", voiceIdentifier: "com.example.no-such-voice")
        XCTAssertEqual(spoken, .failure(.voiceMissing))
    }
}
