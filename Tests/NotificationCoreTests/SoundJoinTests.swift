import XCTest
@testable import NotificationCore

/// Parts put end to end as one sound (sound editor phase 2 plan, Rulings 4 and 12, Task 7): the lengths, the level
/// of each part, and what is refused.
final class SoundJoinTests: XCTestCase {
    private func tone(frames: Int, peak: Float, channels: Int = 2) -> SampleBuffer {
        let wave = (0..<frames).map { peak * Float(sin(Double($0) * 0.3)) }
        var samples = wave
        if frames > 2 { samples[1] = peak }   // so the peak is the number asked for, exactly
        return SampleBuffer(channels: Array(repeating: samples, count: channels))!
    }

    // MARK: - Lengths and order

    func testTheResultIsEveryPieceEndToEndInOrder() throws {
        let a = tone(frames: 1000, peak: 0.8), b = tone(frames: 500, peak: 0.8)
        let joined = try SoundJoin.join([.audio(a), .silence(frames: 240), .audio(b)]).get()
        XCTAssertEqual(joined.frameCount, 1740)
        XCTAssertEqual(joined.channelCount, 2)
        XCTAssertEqual(Array(joined.channels[0][0..<1000]), a.channels[0])
        XCTAssertTrue(joined.channels[0][1000..<1240].allSatisfy { $0 == 0 })
        XCTAssertEqual(Array(joined.channels[1][1240..<1740]), b.channels[1])
        XCTAssertEqual(SoundJoin.frameCount(of: [.audio(a), .silence(frames: 240), .audio(b)]), 1740)
    }

    func testNothingIsEverAddedToAnything() throws {
        // Two parts at full level joined are never more than either: a sum would pass it.
        let joined = try SoundJoin.join([.audio(tone(frames: 800, peak: 0.8)), .audio(tone(frames: 800, peak: 0.8))]).get()
        XCTAssertEqual(joined.peak, 0.8, accuracy: 1e-6)
        XCTAssertEqual(joined.frameCount, 1600)
    }

    func testAMonoPartIsHeardInBothChannels() throws {
        let mono = tone(frames: 600, peak: 0.5, channels: 1)
        let joined = try SoundJoin.join([.audio(mono)]).get()
        XCTAssertEqual(joined.channels[0], mono.channels[0])
        XCTAssertEqual(joined.channels[1], mono.channels[0])
    }

    func testAPartOfMoreThanTwoChannelsGivesItsFirstTwo() throws {
        let wide = SampleBuffer(channels: [[0.5, 0.1], [0.2, 0.1], [0.9, 0.9]])!
        let joined = try SoundJoin.join([.audio(wide)]).get()
        XCTAssertEqual(joined.channels, [[0.5, 0.1], [0.2, 0.1]])
    }

    // MARK: - The level

    func testOnePartOfAudioIsThatPartAsItIsWithSilencesRoundIt() throws {
        let quiet = tone(frames: 700, peak: 0.1)
        XCTAssertEqual(try SoundJoin.join([.audio(quiet)]).get(), quiet, "the samples it always was")
        let padded = try SoundJoin.join([.silence(frames: 100), .audio(quiet), .silence(frames: 50)]).get()
        XCTAssertEqual(Array(padded.channels[0][100..<800]), quiet.channels[0], "nothing to bring it level with")
        XCTAssertEqual(padded.frameCount, 850)
    }

    func testAPatternAloneIsThePatternsOwnRender() throws {
        for preset in PulseDesign.presets {
            XCTAssertEqual(try SoundJoin.join([.audio(preset.design.render())]).get(), preset.design.render(), preset.id)
        }
    }

    func testTwoPartsOfAudioAreEachBroughtToTheOnePeak() throws {
        let loud = tone(frames: 900, peak: 1.0), quiet = tone(frames: 900, peak: 0.2)
        let joined = try SoundJoin.join([.audio(loud), .audio(quiet)]).get()
        let first = SampleBuffer(channels: joined.channels.map { Array($0[0..<900]) })!
        let second = SampleBuffer(channels: joined.channels.map { Array($0[900..<1800]) })!
        XCTAssertEqual(first.peak, SoundJoin.levelledPeak, accuracy: 1e-5)
        XCTAssertEqual(second.peak, SoundJoin.levelledPeak, accuracy: 1e-5)
        XCTAssertEqual(SoundJoin.levelledPeak, PulseDesign.Shape.peak, "a pattern beside a sound is the pattern as it is")
    }

    func testAPatternBesideASoundIsNotChanged() throws {
        let pattern = PulseDesign.steadyBeeps.render()
        let joined = try SoundJoin.join([.audio(pattern), .audio(tone(frames: 4800, peak: 0.3))]).get()
        let head = SampleBuffer(channels: joined.channels.map { Array($0[0..<pattern.frameCount]) })!
        XCTAssertEqual(head.peak, pattern.peak, accuracy: 1e-4)
    }

    func testAPartThatIsNearlyNothingIsRaisedOnlyAsFarAsThePlayerWouldRaiseAQuietFile() throws {
        let faint: Float = 0.002   // about −54 dBFS: heard, and more than 24 dB under the peak
        let joined = try SoundJoin.join([.audio(tone(frames: 500, peak: 0.8)), .audio(tone(frames: 500, peak: faint))]).get()
        let second = SampleBuffer(channels: joined.channels.map { Array($0[500..<1000]) })!
        let most = Float(pow(10, Loudness.maximumBoostDB / 20))
        XCTAssertEqual(second.peak, faint * most, accuracy: 1e-5)
        XCTAssertLessThan(second.peak, SoundJoin.levelledPeak, "it stays quieter than the rest")
        XCTAssertEqual(SoundJoin.levelGain(forPeak: 0.8), 1, accuracy: 1e-6)
        XCTAssertEqual(SoundJoin.levelGain(forPeak: 0), 1)
        XCTAssertEqual(SoundJoin.levelGain(forPeak: .nan), 1)
    }

    func testAPartLouderThanThePeakIsBroughtDownToIt() throws {
        XCTAssertEqual(SoundJoin.levelGain(forPeak: 1.6), 0.5, accuracy: 1e-6)
    }

    // MARK: - What is refused

    func testNoPartsAndOnlySilenceAreRefused() {
        XCTAssertEqual(SoundJoin.join([]), .failure(.noParts))
        XCTAssertEqual(SoundJoin.join([.silence(frames: 4800), .silence(frames: 10)]), .failure(.onlySilence))
    }

    func testAPartWithNothingToHearIsRefusedAndNamedByItsPlace() {
        let good = tone(frames: 500, peak: 0.5)
        let floor = Float(pow(10, Loudness.silenceFloorDBFS / 20))
        XCTAssertEqual(SoundJoin.join([.audio(good), .audio(.silence(frames: 500))]), .failure(.nothingToHear(part: 1)))
        XCTAssertEqual(SoundJoin.join([.audio(tone(frames: 500, peak: floor * 0.9)), .audio(good)]), .failure(.nothingToHear(part: 0)))
        XCTAssertEqual(SoundJoin.join([.silence(frames: 10), .audio(good), .audio(.silence(frames: 0))]), .failure(.nothingToHear(part: 2)))
    }

    func testAPartWithASampleThatIsNotANumberIsRefused() {
        let good = tone(frames: 500, peak: 0.5)
        for bad in [Float.nan, .infinity, -.infinity] {
            var samples = good.channels[0]
            samples[250] = bad
            let part = SampleBuffer(channels: [good.channels[0], samples])!
            XCTAssertEqual(SoundJoin.join([.audio(good), .audio(part)]), .failure(.notANumber(part: 1)), "\(bad)")
        }
    }

    func testPartsThatComeToMoreThanThirtySecondsAreRefusedAndExactlyThirtyAreNot() throws {
        let limit = SoundJoin.Limits.longestFrames
        XCTAssertEqual(limit, 30 * SampleBuffer.sampleRate)
        let half = tone(frames: limit / 2, peak: 0.5)
        XCTAssertEqual(try SoundJoin.join([.audio(half), .audio(half)]).get().frameCount, limit)
        XCTAssertEqual(SoundJoin.join([.audio(half), .silence(frames: 1), .audio(half)]), .failure(.tooLong(frames: limit + 1)))
    }

    func testNothingIsCutShortToFit() {
        let limit = SoundJoin.Limits.longestFrames
        let result = SoundJoin.join([.audio(tone(frames: limit, peak: 0.5)), .silence(frames: 100)])
        XCTAssertEqual(result, .failure(.tooLong(frames: limit + 100)), "refused, and not made a little shorter")
    }

    // MARK: - A silence

    func testASilenceIsHeldToItsRangeAndOneThatIsNotANumberIsTheFallback() {
        XCTAssertEqual(SoundJoin.silenceSeconds(0.5), 0.5)
        XCTAssertEqual(SoundJoin.silenceSeconds(0), SoundJoin.Limits.silenceSeconds.lowerBound)
        XCTAssertEqual(SoundJoin.silenceSeconds(99), SoundJoin.Limits.silenceSeconds.upperBound)
        XCTAssertEqual(SoundJoin.silenceSeconds(.nan), SoundJoin.Limits.fallbackSilenceSeconds)
        XCTAssertTrue(SoundJoin.Limits.silenceSeconds.contains(SoundJoin.Limits.fallbackSilenceSeconds))
        XCTAssertEqual(SoundJoin.Piece.silence(frames: -5).frameCount, 0)
    }
}

/// The list of parts the sheet holds: what it opens as, what may be done to it and what it hands to the join.
final class SoundJoinPartsTests: XCTestCase {
    func testItOpensAsThePatternAlone() {
        let parts = SoundJoinParts()
        XCTAssertEqual(parts.parts, [.pattern])
        XCTAssertTrue(parts.isPatternAlone)
        XCTAssertTrue(parts.hasPattern)
        XCTAssertFalse(parts.canAddPattern, "there is one pattern at most")
        XCTAssertEqual(parts.soundNames, [])
    }

    func testPartsAreAddedAtTheEndAndASoundMayBeAPartTwice() {
        var parts = SoundJoinParts()
        parts.addSound("Glass")
        parts.addSilence()
        parts.addSound("Glass")
        parts.addSound("Alarm")
        XCTAssertEqual(parts.parts, [.pattern, .sound("Glass"), .silence(seconds: SoundJoin.Limits.fallbackSilenceSeconds),
                                     .sound("Glass"), .sound("Alarm")])
        XCTAssertFalse(parts.isPatternAlone)
        XCTAssertEqual(parts.soundNames, ["Glass", "Alarm"], "each once")
        XCTAssertEqual(Set(parts.entries.map(\.id)).count, 5, "every part has a number of its own")
    }

    func testThePatternCanBeRemovedAndAddedAgainAndIsNeverThereTwice() {
        var parts = SoundJoinParts()
        XCTAssertNil(parts.addPattern())
        parts.remove(parts.entries[0].id)
        XCTAssertEqual(parts.parts, [])
        XCTAssertFalse(parts.isPatternAlone)
        XCTAssertTrue(parts.canAddPattern)
        parts.addSound("Glass")
        XCTAssertNotNil(parts.addPattern())
        XCTAssertEqual(parts.parts, [.sound("Glass"), .pattern])
        XCTAssertNil(parts.addPattern())
    }

    func testNoMoreThanTheMostPartsAreHeld() {
        var parts = SoundJoinParts()
        for _ in 1..<SoundJoin.Limits.mostParts { XCTAssertNotNil(parts.addSilence()) }
        XCTAssertFalse(parts.canAdd)
        XCTAssertNil(parts.addSilence())
        XCTAssertNil(parts.addSound("Glass"))
        XCTAssertEqual(parts.entries.count, SoundJoin.Limits.mostParts)
        parts.remove(parts.entries[0].id)
        XCTAssertFalse(parts.canAddPattern == false, "with a place free and no pattern, the pattern may be added")
    }

    func testAPartMovesOnePlaceAndNotPastAnEnd() {
        var parts = SoundJoinParts()
        let glass = parts.addSound("Glass")!, quiet = parts.addSilence()!
        let pattern = parts.entries[0].id
        XCTAssertFalse(parts.canMoveUp(pattern))
        XCTAssertTrue(parts.canMoveDown(pattern))
        XCTAssertFalse(parts.canMoveDown(quiet))
        parts.moveUp(pattern)
        XCTAssertEqual(parts.entries.map(\.id), [pattern, glass, quiet], "the first does not move up")
        parts.moveDown(pattern)
        XCTAssertEqual(parts.entries.map(\.id), [glass, pattern, quiet])
        parts.moveUp(quiet)
        XCTAssertEqual(parts.entries.map(\.id), [glass, quiet, pattern])
        parts.moveDown(pattern)
        XCTAssertEqual(parts.entries.map(\.id), [glass, quiet, pattern], "the last does not move down")
        XCTAssertFalse(parts.canMoveUp(99))
        XCTAssertFalse(parts.canMoveDown(99))
        parts.moveUp(99)
        XCTAssertEqual(parts.entries.count, 3)
    }

    func testOnlyASilencesLengthIsSetAndItIsHeldToItsRange() {
        var parts = SoundJoinParts()
        let glass = parts.addSound("Glass")!, quiet = parts.addSilence()!
        parts.setSilenceSeconds(1.5, for: quiet)
        parts.setSilenceSeconds(1.5, for: glass)
        parts.setSilenceSeconds(1.5, for: parts.entries[0].id)
        XCTAssertEqual(parts.parts, [.pattern, .sound("Glass"), .silence(seconds: 1.5)])
        parts.setSilenceSeconds(100, for: quiet)
        XCTAssertEqual(parts.parts.last, .silence(seconds: SoundJoin.Limits.silenceSeconds.upperBound))
    }

    func testThePiecesAreThePatternTheSoundsAsReadAndTheSilencesInFrames() throws {
        var parts = SoundJoinParts()
        parts.addSilence()
        parts.addSound("Glass")
        let pattern = PulseDesign.doubleTap.render()
        let glass = SampleBuffer(channels: [[0.5, 0.2], [0.5, 0.2]])!
        let pieces = try parts.pieces(pattern: pattern, sounds: ["Glass": glass]).get()
        XCTAssertEqual(pieces, [.audio(pattern), .silence(frames: SampleBuffer.frames(seconds: SoundJoin.Limits.fallbackSilenceSeconds)),
                                .audio(glass)])
    }

    func testASoundThatHasNotBeenReadIsNamedAndNothingIsJoined() {
        var parts = SoundJoinParts()
        parts.addSound("Glass")
        parts.addSound("Gone")
        let glass = SampleBuffer(channels: [[0.5], [0.5]])!
        XCTAssertEqual(parts.pieces(pattern: glass, sounds: ["Glass": glass]), .failure(SoundJoinParts.MissingSound(name: "Gone")))
    }

    func testIsAudioIsEveryPartButASilence() {
        XCTAssertTrue(SoundJoin.Part.pattern.isAudio)
        XCTAssertTrue(SoundJoin.Part.sound("Glass").isAudio)
        XCTAssertFalse(SoundJoin.Part.silence(seconds: 1).isAudio)
    }
}
