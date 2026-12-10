import XCTest
@testable import NotificationCore

/// The pulse pattern of the sound editor's second phase (phase 2 plan, Task 2): its length to the
/// frame, what its samples are, how a choice is held to a range, and that every pattern it can make
/// passes the checks `SoundChecks` holds an edited sound to.
final class PulseDesignTests: XCTestCase {
    private typealias Limits = PulseDesign.Limits

    private let rate = SampleBuffer.sampleRate

    /// 1000 Hz pulses of 0.1 s with 0.05 s between: 4800 frames of pulse and 2400 of gap.
    private func fixture(count: Int = 3, second: Double? = nil) -> PulseDesign {
        PulseDesign(pitchHz: 1000, secondPitchHz: second, pulseSeconds: 0.1, gapSeconds: 0.05, count: count)
    }

    // MARK: - Length

    func testLengthIsCountPulsesAndTheGapsBetweenThemToTheFrame() {
        // (count, pulse, gap, frames) with the frames written out and not worked from the same sum.
        let table: [(Int, Double, Double, Int)] = [
            (1, 0.1, 0.5, 4_800),            // one pulse has no gap, whatever the gap says
            (3, 0.1, 0.05, 19_200),          // 3 × 4800 + 2 × 2400
            (5, 0.2, 0, 48_000),             // no gap: 5 × 9600
            (2, 0.5, 0.25, 60_000),          // 2 × 24000 + 12000
            (1, 2, 0, 96_000),
            (4, 0.08, 0.02, 18_240),         // 4 × 3840 + 3 × 960
        ]
        for (count, pulse, gap, frames) in table {
            let design = PulseDesign(pitchHz: 800, pulseSeconds: pulse, gapSeconds: gap, count: count)
            XCTAssertEqual(design.count, count)
            XCTAssertEqual(design.frameCount, frames, "count \(count), pulse \(pulse), gap \(gap)")
            XCTAssertEqual(design.render().frameCount, frames, "count \(count), pulse \(pulse), gap \(gap)")
        }
    }

    func testThereIsNoSilenceBeforeTheFirstPulseOrAfterTheLast() {
        let design = fixture()
        let samples = design.render().channels[0]
        // The first pulse begins at frame 0, and the last frame is the last frame of the last fall.
        XCTAssertNotEqual(samples[1], 0)
        XCTAssertNotEqual(samples[samples.count - 2], 0)
    }

    // MARK: - What the samples are

    func testTwoRendersAreEqualBothChannelsAreAndThePeakIsTheFixedOne() {
        for design in [fixture(), PulseDesign.twoTone, PulseDesign.rapidRun] {
            let first = design.render()
            XCTAssertEqual(first, design.render())
            XCTAssertEqual(first.channelCount, 2)
            XCTAssertEqual(first.channels[0], first.channels[1])
            XCTAssertLessThanOrEqual(first.peak, PulseDesign.Shape.peak)
            XCTAssertGreaterThan(first.peak, PulseDesign.Shape.peak * 0.99, "\(design)")
        }
    }

    func testAPulseBeginsAtZeroAndEachGapIsZeros() {
        let design = fixture()
        let samples = design.render().channels[0]
        for pulse in 0..<3 {
            XCTAssertEqual(samples[pulse * 7_200], 0, "pulse \(pulse)")
            XCTAssertEqual(samples[pulse * 7_200 + 4_799], 0, "the end of pulse \(pulse)")
        }
        for gapStart in [4_800, 12_000] {
            XCTAssertTrue(samples[gapStart..<(gapStart + 2_400)].allSatisfy { $0 == 0 })
        }
    }

    /// The pulse's own sign changes, not counting its zero ends: a sine of f hertz crosses 2f times a
    /// second, so a pulse of 0.1 s at 1000 Hz crosses 200 times. The first and last sample are zeros
    /// that belong to neither side and the rise and fall cannot add one, so the count is 200 within
    /// 2, one for each end.
    private func crossings(_ samples: ArraySlice<Float>) -> Int {
        var count = 0
        var previous: Float = 0
        for sample in samples where sample != 0 {
            if previous != 0, (sample > 0) != (previous > 0) { count += 1 }
            previous = sample
        }
        return count
    }

    func testZeroCrossingsAreThoseOfThePitch() {
        for pitch in [200.0, 440, 1000, 4000, 6000] {
            let design = PulseDesign(pitchHz: pitch, pulseSeconds: 0.1, gapSeconds: 0, count: 1)
            let found = crossings(design.render().channels[0][...])
            XCTAssertEqual(Double(found), 2 * pitch * 0.1, accuracy: 2, "\(pitch) Hz")
        }
    }

    func testPulsesTakeTheTwoPitchesInTurn() {
        let design = fixture(count: 4, second: 2000)
        let samples = design.render().channels[0]
        let expected = [200.0, 400, 200, 400]
        for (index, crossingsExpected) in expected.enumerated() {
            let start = index * 7_200
            let found = crossings(samples[start..<(start + 4_800)])
            XCTAssertEqual(Double(found), crossingsExpected, accuracy: 2, "pulse \(index)")
        }
    }

    func testWithoutASecondPitchEveryPulseHasTheFirst() {
        let samples = fixture(count: 3).render().channels[0]
        for index in 0..<3 {
            let start = index * 7_200
            XCTAssertEqual(Double(crossings(samples[start..<(start + 4_800)])), 200, accuracy: 2)
        }
    }

    /// The pulse is a sine that begins at phase 0, under a raised cosine rise of 24 ms: each sample
    /// worked out here from the formulas and not from the code's own steps. A pulse that began at
    /// another phase would still start at zero, since the rise is zero there, so the values are what hold the phase.
    func testASampleOfTheRiseIsTheSineOfItsPhaseUnderTheRaisedCosine() {
        let design = PulseDesign(pitchHz: 1000, pulseSeconds: 0.1, gapSeconds: 0, count: 1)
        let samples = design.render().channels[0]
        for n in [1, 7, 100, 333, 800, 1_151] {
            let rise = 0.5 * (1 - cos(Double.pi * Double(n) / 1_152))
            let wave = sin(2 * Double.pi * 1000 * Double(n) / Double(rate))
            XCTAssertEqual(Double(samples[n]), Double(PulseDesign.Shape.peak) * rise * wave, accuracy: 1e-6, "frame \(n)")
        }
        // And past the rise it is the sine alone.
        XCTAssertEqual(Double(samples[2_000]), Double(PulseDesign.Shape.peak) * sin(2 * Double.pi * 1000 * 2_000 / Double(rate)),
                       accuracy: 1e-6)
    }

    func testThePulseRisesOver24MsAndFallsOver10Ms() {
        let design = PulseDesign(pitchHz: 1000, pulseSeconds: Limits.pulseSeconds.lowerBound, gapSeconds: 0, count: 1)
        let samples = design.render().channels[0]
        XCTAssertEqual(samples.count, 3_840)
        let peak = PulseDesign.Shape.peak
        // Half way up the rise of 1152 frames the gain is a half, and from its end the pulse is at full level.
        XCTAssertLessThanOrEqual(samples[0..<576].map { abs($0) }.max()!, peak * 0.5 + 1e-6)
        XCTAssertGreaterThan(samples[1_152..<1_400].map { abs($0) }.max()!, peak * 0.99)
        // The fall is the last 480 frames, half way down at 240.
        XCTAssertLessThanOrEqual(samples[3_600..<3_840].map { abs($0) }.max()!, peak * 0.5 + 1e-6)
        XCTAssertGreaterThan(samples[3_100..<3_360].map { abs($0) }.max()!, peak * 0.99)
    }

    func testARiseOrFallLongerThanAThirdOfThePulseIsHeldToAThird() {
        // A rise asked for as 1 s on a pulse of 3840 frames is 1280 frames, and the middle third is at full level.
        let design = PulseDesign(pitchHz: 1000, pulseSeconds: Limits.pulseSeconds.lowerBound, gapSeconds: 0, count: 1)
        let samples = design.render(riseSeconds: 1).channels[0]
        XCTAssertLessThanOrEqual(samples[0..<640].map { abs($0) }.max()!, PulseDesign.Shape.peak * 0.5 + 1e-6)
        XCTAssertGreaterThan(samples[1_280..<1_500].map { abs($0) }.max()!, PulseDesign.Shape.peak * 0.99)
    }

    // MARK: - Clamping

    private func assertValid(_ design: PulseDesign, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(Limits.pitchHz.contains(design.pitchHz), "pitch \(design.pitchHz)", file: file, line: line)
        if let second = design.secondPitchHz {
            XCTAssertTrue(Limits.pitchHz.contains(second), "second pitch \(second)", file: file, line: line)
        }
        XCTAssertTrue(Limits.pulseSeconds.contains(design.pulseSeconds), "pulse \(design.pulseSeconds)", file: file, line: line)
        XCTAssertTrue(Limits.gapSeconds.contains(design.gapSeconds), "gap \(design.gapSeconds)", file: file, line: line)
        XCTAssertTrue(Limits.count.contains(design.count), "count \(design.count)", file: file, line: line)
        XCTAssertLessThanOrEqual(design.frameCount, SoundRecipe.savableFrames, file: file, line: line)
    }

    func testAnyNumberGivesAValidDesign() {
        let odd: [Double] = [.nan, .infinity, -.infinity, 0, -1, 1e300, -1e300, .leastNonzeroMagnitude, .greatestFiniteMagnitude]
        for a in odd {
            for b in odd {
                let design = PulseDesign(pitchHz: a, secondPitchHz: b, pulseSeconds: b, gapSeconds: a, count: Int.max)
                assertValid(design)
                assertValid(PulseDesign(pitchHz: b, secondPitchHz: a, pulseSeconds: a, gapSeconds: b, count: Int.min))
            }
        }
    }

    func testNotANumberBecomesTheFallbackAndASecondPitchThatIsNotANumberIsNone() {
        let design = PulseDesign(pitchHz: .nan, secondPitchHz: .nan, pulseSeconds: .nan, gapSeconds: .nan, count: 0)
        XCTAssertEqual(design.pitchHz, Limits.fallbackPitchHz)
        XCTAssertNil(design.secondPitchHz)
        XCTAssertEqual(design.pulseSeconds, Limits.fallbackPulseSeconds)
        XCTAssertEqual(design.gapSeconds, Limits.fallbackGapSeconds)
        XCTAssertEqual(design.count, Limits.count.lowerBound)
    }

    func testInfinitiesAreTheEndsOfTheirRanges() {
        let high = PulseDesign(pitchHz: .infinity, secondPitchHz: .infinity, pulseSeconds: .infinity, gapSeconds: .infinity, count: 1)
        XCTAssertEqual(high.pitchHz, Limits.pitchHz.upperBound)
        XCTAssertEqual(high.secondPitchHz, Limits.pitchHz.upperBound)
        XCTAssertEqual(high.pulseSeconds, Limits.pulseSeconds.upperBound)
        XCTAssertEqual(high.gapSeconds, Limits.gapSeconds.upperBound)
        let low = PulseDesign(pitchHz: -.infinity, secondPitchHz: -.infinity, pulseSeconds: -.infinity, gapSeconds: -.infinity, count: 1)
        XCTAssertEqual(low.pitchHz, Limits.pitchHz.lowerBound)
        XCTAssertEqual(low.secondPitchHz, Limits.pitchHz.lowerBound)
        XCTAssertEqual(low.pulseSeconds, Limits.pulseSeconds.lowerBound)
        XCTAssertEqual(low.gapSeconds, Limits.gapSeconds.lowerBound)
    }

    func testTheCountIsLoweredToKeepThirtySecondsAndNoMoreThanThat() {
        // 2 s pulses and 2 s gaps: 8 of them are exactly 30 s and 9 are 34 s.
        let design = PulseDesign(pitchHz: 800, pulseSeconds: 2, gapSeconds: 2, count: 60)
        XCTAssertEqual(design.count, 8)
        XCTAssertEqual(design.frameCount, SoundRecipe.savableFrames)
        // Whatever the pulse and the gap, one more would not fit, or the count is the most there is.
        for pulse in [0.08, 0.3, 1, 2] {
            for gap in [0, 0.1, 0.7, 2] {
                let made = PulseDesign(pitchHz: 800, pulseSeconds: pulse, gapSeconds: gap, count: Limits.count.upperBound)
                assertValid(made)
                let more = made.count + 1
                let longer = more * SampleBuffer.frames(seconds: pulse) + (more - 1) * SampleBuffer.frames(seconds: gap)
                XCTAssertTrue(made.count == Limits.count.upperBound || longer > SoundRecipe.savableFrames,
                              "pulse \(pulse), gap \(gap)")
            }
        }
    }

    func testTheSettersClampAndKeepThePatternWithinThirtySeconds() {
        var design = PulseDesign(pitchHz: 800, pulseSeconds: 0.5, gapSeconds: 0.5, count: 30)
        XCTAssertEqual(design.count, 30)
        design.setPulseSeconds(2)
        assertValid(design)
        XCTAssertEqual(design.count, 12)
        design.setGapSeconds(.nan)
        XCTAssertEqual(design.gapSeconds, Limits.fallbackGapSeconds)
        design.setPitchHz(.infinity)
        XCTAssertEqual(design.pitchHz, Limits.pitchHz.upperBound)
        design.setSecondPitchHz(-5)
        XCTAssertEqual(design.secondPitchHz, Limits.pitchHz.lowerBound)
        design.setSecondPitchHz(nil)
        XCTAssertNil(design.secondPitchHz)
        design.setCount(Int.max)
        assertValid(design)
        design.setCount(-4)
        XCTAssertEqual(design.count, 1)
    }

    // MARK: - More urgent

    func testMoreUrgentIsOneFixedStep() {
        let step = PulseDesign.UrgencyStep.self
        let before = PulseDesign(pitchHz: 800, secondPitchHz: 1000, pulseSeconds: 0.2, gapSeconds: 0.2, count: 4)
        let after = before.moreUrgent()
        XCTAssertEqual(after.gapSeconds, 0.2 * step.gapFactor, accuracy: 1e-12)
        XCTAssertEqual(after.pitchHz, 800 * step.pitchFactor, accuracy: 1e-9)
        XCTAssertEqual(after.secondPitchHz ?? 0, 1000 * step.pitchFactor, accuracy: 1e-9)
        XCTAssertEqual(after.count, 4 + step.extraPulses)
        XCTAssertEqual(after.pulseSeconds, 0.2)
        XCTAssertLessThan(after.gapSeconds, before.gapSeconds)
        XCTAssertGreaterThan(after.pitchHz, before.pitchHz)
        XCTAssertGreaterThan(after.count, before.count)
    }

    func testMoreUrgentStaysWithinTheRangesAndThirtySeconds() {
        var design = PulseDesign(pitchHz: 5000, secondPitchHz: 5900, pulseSeconds: 1.5, gapSeconds: 0, count: 12)
        for _ in 0..<10 {
            design = design.moreUrgent()
            assertValid(design)
        }
        XCTAssertEqual(design.pitchHz, Limits.pitchHz.upperBound)
        XCTAssertEqual(design.gapSeconds, 0)
        XCTAssertEqual(design.count, 20, "30 s of 1.5 s pulses")
    }

    // MARK: - The sweep

    /// Every corner of every range, every preset, and four steps of `moreUrgent()` from each.
    private func sweep() -> [PulseDesign] { Self.sweepDesigns }

    private static let sweepDesigns: [PulseDesign] = makeSweep()

    private static func makeSweep() -> [PulseDesign] {
        var designs: [PulseDesign] = PulseDesign.presets.map(\.design)
        let pitches = [Limits.pitchHz.lowerBound, Limits.pitchHz.upperBound]
        let seconds: [Double?] = [nil] + pitches
        for pitch in pitches {
            for second in seconds {
                for pulse in [Limits.pulseSeconds.lowerBound, Limits.pulseSeconds.upperBound] {
                    for gap in [Limits.gapSeconds.lowerBound, Limits.gapSeconds.upperBound] {
                        for count in [Limits.count.lowerBound, Limits.count.upperBound] {
                            designs.append(PulseDesign(pitchHz: pitch, secondPitchHz: second, pulseSeconds: pulse,
                                                       gapSeconds: gap, count: count))
                        }
                    }
                }
            }
        }
        var all: [PulseDesign] = []
        for start in designs {
            var step = start
            for _ in 0...4 {
                if !all.contains(step) { all.append(step) }
                step = step.moreUrgent()
            }
        }
        return all
    }

    func testTheSweepCoversTheCornersThePresetsAndTheirSteps() {
        let designs = sweep()
        XCTAssertTrue(designs.contains(PulseDesign.steadyBeeps.moreUrgent().moreUrgent().moreUrgent().moreUrgent()))
        XCTAssertTrue(designs.contains(PulseDesign(pitchHz: 200, secondPitchHz: 6000, pulseSeconds: 2, gapSeconds: 2, count: 60)))
        XCTAssertGreaterThan(designs.count, 100)
    }

    func testNoPatternGetsAFindingButTooShortAndThatExactlyWhenItIsUnderTheChecksLimit() {
        for design in sweep() {
            let samples = design.render()
            let kinds = SoundChecks.findings(in: samples).map(\.kind)
            let tooShort = samples.frameCount < SoundChecks.Limits.shortestFrames
            XCTAssertEqual(kinds, tooShort ? [.tooShort] : [], "\(design)")
        }
    }

    func testTheSweepCanFail() {
        // The rise set to 5 ms, which a pulse must not have, gives a start the check calls abrupt
        // somewhere in the sweep: so that the sweep above passing means something.
        XCTAssertTrue(sweep().contains { design in
            SoundChecks.findings(in: design.render(riseSeconds: 0.005)).contains { $0.kind == .startsAbruptly }
        })
    }

    // MARK: - Presets

    func testPresetsAreNamedDistinctAndValid() {
        let presets = PulseDesign.presets
        XCTAssertEqual(Set(presets.map(\.id)).count, presets.count)
        XCTAssertEqual(Set(presets.map(\.name)).count, presets.count)
        XCTAssertTrue(presets.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty })
        XCTAssertEqual(Set(presets.map(\.design.pitchHz)).count > 1, true)
        for preset in presets {
            assertValid(preset.design)
            // A preset is held to its own ranges, so that clamping it changes nothing.
            let d = preset.design
            XCTAssertEqual(d, PulseDesign(pitchHz: d.pitchHz, secondPitchHz: d.secondPitchHz, pulseSeconds: d.pulseSeconds,
                                          gapSeconds: d.gapSeconds, count: d.count))
        }
    }

    func testAdviceThresholdsSitInsideTheRangeOfPitch() {
        XCTAssertTrue(Limits.pitchHz.contains(Limits.adviseLowPitchBelowHz))
        XCTAssertTrue(Limits.pitchHz.contains(Limits.adviseHighPitchAboveHz))
        XCTAssertEqual(Limits.adviseLowPitchBelowHz, 300)
        XCTAssertEqual(Limits.adviseHighPitchAboveHz, 4000)
    }
}
