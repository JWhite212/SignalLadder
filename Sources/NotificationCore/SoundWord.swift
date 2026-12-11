// Sources/NotificationCore/SoundWord.swift
import Foundation

/// A word, or a short phrase, spoken once and kept as sound to be a part of a made sound (sound editor phase 2 plan,
/// Ruling 13 and Task 8).
///
/// **The word is kept as audio, and the word is not kept.** What is typed is spoken once by a voice of the Mac's into
/// samples, and the samples are the part. The text is held only by the sheet, for as long as it is open, to name the
/// row; it is written nowhere and logged nowhere, and the sound that is made needs no voice afterwards.
///
/// **What was spoken is trimmed and levelled here.** A voice leaves a breath of nothing before and after a word, which
/// between two parts would be a gap no one asked for, so what is quieter than `Limits.quietRatio` of the word's own peak
/// is cut from each end, with `Limits.paddingSeconds` left so that a soft first consonant is not clipped. Voices peak
/// from about 13 dB below full scale to just under it, so the word is then brought to the peak a pattern is rendered
/// at, by at most the boost the player gives a quiet file, whether or not it is the only part.
public enum SoundWord {
    /// What a spoken part is held to.
    public enum Limits {
        /// The most characters a spoken part may say (the owner's answer of 2026-12-11): a word or a short phrase. A
        /// longer line is what a rule's own speech is for.
        public static let mostCharacters = 40
        /// The longest what was spoken may be, in seconds, and how long a voice is given to speak it.
        public static let mostSeconds: Double = 15
        /// What is cut from each end is quieter than this much of the word's own peak: 50 dB below it.
        public static let quietRatio: Float = 0.003_162_277_7
        /// How much is left before the first and after the last sample that is heard.
        public static let paddingSeconds = 0.02
        /// The longest what was spoken may be, in frames.
        public static var mostFrames: Int { SampleBuffer.frames(seconds: mostSeconds) }
    }

    /// A word as a part: which it is among the words spoken in this sheet, what was typed, and the voice's name, for
    /// the row. The samples are kept beside the list under `key`, as a sound's are under its name.
    public struct Spoken: Equatable, Sendable {
        public let key: Int
        public let text: String
        public let voiceName: String

        public init(key: Int, text: String, voiceName: String) {
            self.key = key
            self.text = text
            self.voiceName = voiceName
        }
    }

    /// Why a word did not become a part. The words a person reads for each are `PulseDesignText`'s.
    public enum Failure: Error, Equatable, Sendable {
        /// Nothing was typed.
        case empty
        /// More was typed than a spoken part may say.
        case tooManyCharacters
        /// An alert is playing, or began while the word was being spoken.
        case alertPlaying
        /// The voice is not installed.
        case voiceMissing
        /// The voice's audio cannot be used.
        case voiceUnplayable
        /// The voice did not finish in the time it is given.
        case timedOut
        /// What was spoken is longer than a spoken part may be.
        case tooLong
        /// Nothing that would be heard was spoken.
        case silent
    }

    /// What was typed, as what is spoken: with no space at either end and one space between words, or why it cannot
    /// be spoken. A new line is a space.
    public static func text(_ typed: String) -> Result<String, Failure> {
        let words = typed.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
        let joined = words.joined(separator: " ")
        guard !joined.isEmpty else { return .failure(.empty) }
        guard joined.count <= Limits.mostCharacters else { return .failure(.tooManyCharacters) }
        return .success(joined)
    }

    /// What a voice spoke, as the part it becomes: trimmed at each end and brought to the level of the other parts, or
    /// why it is not one.
    public static func shaped(_ spoken: SampleBuffer) -> Result<SampleBuffer, Failure> {
        guard spoken.channels.allSatisfy({ $0.allSatisfy(\.isFinite) }) else { return .failure(.silent) }
        let peak = spoken.peak
        guard Loudness.isAudible(peak: peak) else { return .failure(.silent) }
        let floor = peak * Limits.quietRatio
        var first = spoken.frameCount
        var last = -1
        for channel in spoken.channels {
            if let index = channel.firstIndex(where: { abs($0) >= floor }) { first = min(first, index) }
            if let index = channel.lastIndex(where: { abs($0) >= floor }) { last = max(last, index) }
        }
        guard last >= first else { return .failure(.silent) }
        let padding = SampleBuffer.frames(seconds: Limits.paddingSeconds)
        let from = max(first - padding, 0)
        let to = min(last + padding, spoken.frameCount - 1)
        guard to - from + 1 <= Limits.mostFrames else { return .failure(.tooLong) }
        let gain = SoundJoin.levelGain(forPeak: peak)
        let channels = spoken.channels.map { channel in channel[from...to].map { $0 * gain } }
        guard let shaped = SampleBuffer(channels: channels) else { return .failure(.silent) }
        return .success(shaped)
    }
}
