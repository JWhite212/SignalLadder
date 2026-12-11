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
}
