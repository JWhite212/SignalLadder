// Sources/NotificationCore/PulseDesign.swift
import Foundation

/// An alert sound described as a pattern of pulses, and the samples it makes (sound editor phase 2
/// plan, Ruling 5, Ruling 6 and Ruling 7).
///
/// A pulse is a sine wave of one pitch. The pattern is `count` pulses of `pulseSeconds` with
/// `gapSeconds` of nothing between them, and, when there is a second pitch, the pulses take the two
/// pitches in turn: the first, the second, the first, and so on. It is a value of numbers, so it is
/// `Sendable` and can be made off the main actor, and it can never hold a choice that cannot be
/// rendered: every way of making or changing one clamps what it is given, and a pattern that would
/// be longer than the player plays has its count lowered until it is not.
public struct PulseDesign: Equatable, Sendable {

    // MARK: - What a pattern may be

    /// The ranges a choice is held to, and the figures `moreUrgent()` steps by. They are kept here
    /// and nowhere else, so that setting them by ear changes numbers and not code.
    public enum Limits {
        /// The pitch of a pulse, in hertz. Below 200 a laptop's speakers make little of a tone, and
        /// above 6000 a pulse is both shrill and sampled at fewer than eight points a wave.
        public static let pitchHz: ClosedRange<Double> = 200...6000
        /// The shortest and longest a pulse may last, in seconds. Under 80 ms a pulse could not have
        /// its rise: the rise is held to a third of the pulse, and a rise shorter than about 20 ms
        /// reaches half its level inside the 10 ms in which `SoundChecks` calls a start abrupt.
        public static let pulseSeconds: ClosedRange<Double> = 0.08...2
        /// The silence between two pulses, in seconds. 0 is allowed: pulses end to end make a tone
        /// that is broken only by the fall and the rise.
        public static let gapSeconds: ClosedRange<Double> = 0...2
        /// How many pulses. The pattern as a whole is also held to 30 seconds, which is the
        /// tighter limit for all but short pulses.
        public static let count: ClosedRange<Int> = 1...60
        /// The longest the whole pattern may be, in frames: what an edited sound may be saved at.
        public static var longestFrames: Int { SoundRecipe.savableFrames }

        /// What a choice that is not a number becomes. Each lies inside its range.
        public static let fallbackPitchHz = 880.0
        public static let fallbackPulseSeconds = 0.15
        public static let fallbackGapSeconds = 0.15
        public static let fallbackCount = 3

        /// Pitches the sheet should say a word about, and does not stop: low enough that a laptop's
        /// speakers lose it, and high enough to be hard to hear for an older ear.
        public static let adviseLowPitchBelowHz = 300.0
        public static let adviseHighPitchAboveHz = 4000.0
    }

    /// What `moreUrgent()` does, once: the gap is shortened by a factor, the pitches are raised by
    /// a factor and pulses are added. Urgency is in the pattern and not in the level, since the
    /// player brings every sound to one peak (Ruling 5). These are provisional and set by ear.
    public enum UrgencyStep {
        /// A gap becomes this fraction of itself, so a gap of nothing stays nothing.
        public static let gapFactor = 0.6
        /// A pitch is multiplied by this, about a major third.
        public static let pitchFactor = 1.25
        /// This many pulses more.
        public static let extraPulses = 2
    }

    /// How a pulse is shaped and how loud the pattern is.
    public enum Shape {
        /// The rise at the start of a pulse and the fall at its end, each a raised cosine and each at
        /// most a third of the pulse, so that a pulse always begins and ends at nothing and cannot click.
        public static let riseSeconds = 0.024
        public static let fallSeconds = 0.010
        /// The most any sample of the pattern reaches, below full scale so that nothing is clipped
        /// and a 16-bit file of it holds it exactly. The player brings the sound to its own peak
        /// when it plays, so this is not the loudness anyone hears.
        public static let peak: Float = 0.8
    }

    // MARK: - The pattern

    /// The pitch of the first pulse and of every other one after it, in hertz.
    public private(set) var pitchHz: Double
    /// The pitch of the second pulse and of every other one after it, or nil for one pitch throughout.
    public private(set) var secondPitchHz: Double?
    /// The length of a pulse, in seconds, rise and fall included.
    public private(set) var pulseSeconds: Double
    /// The silence between one pulse and the next, in seconds.
    public private(set) var gapSeconds: Double
    /// The number of pulses.
    public private(set) var count: Int

    /// A pattern, with every choice clamped to its range: a value that is not a number becomes its
    /// fallback (a second pitch that is not a number is none), an infinity becomes the end of the
    /// range it is past, and a count that would make the pattern longer than 30 seconds is lowered.
    public init(pitchHz: Double, secondPitchHz: Double? = nil, pulseSeconds: Double, gapSeconds: Double, count: Int) {
        self.pitchHz = pitchHz
        self.secondPitchHz = secondPitchHz
        self.pulseSeconds = pulseSeconds
        self.gapSeconds = gapSeconds
        self.count = count
        settle()
    }

    public mutating func setPitchHz(_ value: Double) {
        pitchHz = value
        settle()
    }

    public mutating func setSecondPitchHz(_ value: Double?) {
        secondPitchHz = value
        settle()
    }

    public mutating func setPulseSeconds(_ value: Double) {
        pulseSeconds = value
        settle()
    }

    public mutating func setGapSeconds(_ value: Double) {
        gapSeconds = value
        settle()
    }

    public mutating func setCount(_ value: Int) {
        count = value
        settle()
    }

    /// Brings every choice to a valid one. Idempotent. The count is lowered, not the pulse or the
    /// gap, for a pattern that is too long: what someone chose to hear is kept and there is less of it.
    private mutating func settle() {
        pitchHz = Self.clamp(pitchHz, to: Limits.pitchHz, fallback: Limits.fallbackPitchHz)
        secondPitchHz = secondPitchHz.flatMap { $0.isNaN ? nil : Self.clamp($0, to: Limits.pitchHz, fallback: Limits.fallbackPitchHz) }
        pulseSeconds = Self.clamp(pulseSeconds, to: Limits.pulseSeconds, fallback: Limits.fallbackPulseSeconds)
        gapSeconds = Self.clamp(gapSeconds, to: Limits.gapSeconds, fallback: Limits.fallbackGapSeconds)
        let wanted = min(max(count, Limits.count.lowerBound), Limits.count.upperBound)
        // count × pulse + (count − 1) × gap ≤ longest, in frames, so count ≤ (longest + gap) / (pulse + gap).
        let pulseFrames = SampleBuffer.frames(seconds: pulseSeconds)
        let gapFrames = SampleBuffer.frames(seconds: gapSeconds)
        let fitting = (Limits.longestFrames + gapFrames) / (pulseFrames + gapFrames)
        count = max(1, min(wanted, fitting))
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        guard !value.isNaN else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    // MARK: - Length

    /// The length of a pulse in frames. The only place the pulse's time becomes frames, for the
    /// length, the render and the limit on the count alike.
    private var pulseFrames: Int { SampleBuffer.frames(seconds: pulseSeconds) }
    private var gapFrames: Int { SampleBuffer.frames(seconds: gapSeconds) }

    /// The frames of the whole pattern: count × pulse + (count − 1) × gap, with nothing before the
    /// first pulse and nothing after the last.
    public var frameCount: Int { count * pulseFrames + (count - 1) * gapFrames }

    public var duration: TimeInterval { SampleBuffer.seconds(frames: frameCount) }

    // MARK: - More urgent

    /// The same pattern one step more urgent: a shorter gap, higher pitches and more pulses, by
    /// `UrgencyStep`, and clamped as any pattern is. At the end of a range that choice stays there.
    public func moreUrgent() -> PulseDesign {
        PulseDesign(pitchHz: pitchHz * UrgencyStep.pitchFactor,
                    secondPitchHz: secondPitchHz.map { $0 * UrgencyStep.pitchFactor },
                    pulseSeconds: pulseSeconds,
                    gapSeconds: gapSeconds * UrgencyStep.gapFactor,
                    count: count + UrgencyStep.extraPulses)
    }

    // MARK: - Render

    /// The samples of the pattern: stereo at 48 kHz, both channels the same. Each pulse is a sine that
    /// begins at phase 0, shaped by a raised-cosine rise and fall; the gaps are zeros.
    public func render() -> SampleBuffer {
        render(riseSeconds: Shape.riseSeconds)
    }

    /// `render()` with the rise given, so that a test can show the checks would notice a pulse that
    /// begins too fast. Not for use anywhere else.
    func render(riseSeconds: Double) -> SampleBuffer {
        let pulse = pulseFrames
        let gap = gapFrames
        let third = pulse / 3
        let rise = min(SampleBuffer.frames(seconds: riseSeconds), third)
        let fall = min(SampleBuffer.frames(seconds: Shape.fallSeconds), third)
        var samples = [Float](repeating: 0, count: frameCount)
        for index in 0..<count {
            let hertz = index % 2 == 1 ? (secondPitchHz ?? pitchHz) : pitchHz
            let start = index * (pulse + gap)
            for n in 0..<pulse {
                var gain = 1.0
                if n < rise {
                    gain = 0.5 * (1 - cos(Double.pi * Double(n) / Double(rise)))
                }
                let fromEnd = pulse - 1 - n
                if fromEnd < fall {
                    gain *= 0.5 * (1 - cos(Double.pi * Double(fromEnd) / Double(fall)))
                }
                let wave = sin(2 * Double.pi * hertz * Double(n) / Double(SampleBuffer.sampleRate))
                samples[start + n] = Float(Double(Shape.peak) * gain * wave)
            }
        }
        return SampleBuffer(channels: [samples, samples])!
    }

    // MARK: - Presets

    /// A pattern to start from, with a name for the sheet to word. The names here identify a preset
    /// in code and are for the words of the sheet to replace (Task 4).
    public struct Preset: Equatable, Sendable {
        public let id: String
        public let name: String
        public let design: PulseDesign
    }

    public static let steadyBeeps = PulseDesign(pitchHz: 880, pulseSeconds: 0.15, gapSeconds: 0.15, count: 3)
    public static let doubleTap = PulseDesign(pitchHz: 1200, pulseSeconds: 0.1, gapSeconds: 0.08, count: 2)
    public static let twoTone = PulseDesign(pitchHz: 700, secondPitchHz: 1000, pulseSeconds: 0.2, gapSeconds: 0.1, count: 4)
    public static let lowPulses = PulseDesign(pitchHz: 440, pulseSeconds: 0.4, gapSeconds: 0.3, count: 3)
    public static let rapidRun = PulseDesign(pitchHz: 1500, pulseSeconds: 0.08, gapSeconds: 0.04, count: 12)
    public static let longTone = PulseDesign(pitchHz: 600, pulseSeconds: 1, gapSeconds: 0, count: 1)

    /// Every preset, in the order a list shows them.
    public static let presets: [Preset] = [
        Preset(id: "steady-beeps", name: "Steady beeps", design: steadyBeeps),
        Preset(id: "double-tap", name: "Double tap", design: doubleTap),
        Preset(id: "two-tone", name: "Two tone", design: twoTone),
        Preset(id: "low-pulses", name: "Low pulses", design: lowPulses),
        Preset(id: "rapid-run", name: "Rapid run", design: rapidRun),
        Preset(id: "long-tone", name: "Long tone", design: longTone),
    ]
}
