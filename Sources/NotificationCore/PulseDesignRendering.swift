// Sources/NotificationCore/PulseDesignRendering.swift
import Foundation

/// What a render of a pattern hands the sheet: the samples, what the checks say of them and the gain a preview is
/// played at (sound editor phase 2 plan, Rulings 8 and 9). The editor's `SoundRendered`, without the columns of a
/// waveform, which the sheet does not draw.
public struct PulseDesignRendered: Equatable, Sendable {
    public let samples: SampleBuffer
    public let findings: [SoundFinding]
    /// The gain the whole pattern would be given as an alert, with the alert's own gain in it, which the preview is
    /// played at so that it is heard as the alert would be. nil when the pattern is below the silence floor and no
    /// alert of it would be heard.
    public let previewGainDB: Double?

    public var canBeHeard: Bool { previewGainDB != nil }
}

/// The one call a render of a pattern is, made over values only, so that it can run off the main actor and be swapped
/// in whole (Ruling 9). The pattern is rendered by `PulseDesign.render()` and by nothing else.
public enum PulseDesignRendering {
    /// Renders `design`, and works out from the result, once and from all of it, what is said of it and what a preview
    /// is played at.
    public static func render(_ design: PulseDesign, ruleGainDB: Double) -> PulseDesignRendered {
        let samples = design.render()
        return PulseDesignRendered(samples: samples,
                                   findings: SoundChecks.findings(in: samples),
                                   previewGainDB: Loudness.appliedGainDB(forPeak: samples.peak, ruleGainDB: ruleGainDB))
    }

    /// Renders the sheet's parts as one sound (Task 7, Ruling 12): the pattern where it is a part, each sound as it was
    /// read and each silence, put end to end by `SoundJoin`, with what is said of the whole and what a preview of the
    /// whole is played at. The pattern alone is the pattern's own render, by the call above, so that a sheet no part
    /// was added to makes the samples it always made. The pattern is not rendered where it is not a part.
    /// A word that is a part (Task 8) is the samples it was spoken as, which are handed in as the sounds are.
    public static func render(_ design: PulseDesign, parts: SoundJoinParts, sounds: [String: SampleBuffer],
                              words: [Int: SampleBuffer] = [:], ruleGainDB: Double) -> PulseJoinResult {
        if parts.isPatternAlone { return .success(render(design, ruleGainDB: ruleGainDB)) }
        let pattern = parts.hasPattern ? design.render() : SampleBuffer.silence(frames: 0)
        let pieces: [SoundJoin.Piece]
        switch parts.pieces(pattern: pattern, sounds: sounds, words: words) {
        case .failure(let missing): return .failure(.notRead(name: missing.name))
        case .success(let made): pieces = made
        }
        switch SoundJoin.join(pieces) {
        case .failure(let failure): return .failure(.join(failure))
        case .success(let samples):
            return .success(PulseDesignRendered(samples: samples, findings: SoundChecks.findings(in: samples),
                                                previewGainDB: Loudness.appliedGainDB(forPeak: samples.peak,
                                                                                      ruleGainDB: ruleGainDB)))
        }
    }
}
