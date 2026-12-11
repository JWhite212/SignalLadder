import XCTest
@testable import NotificationCore

/// What a render of a pattern hands the sheet (sound editor phase 2 plan, Rulings 8 and 9): the samples `PulseDesign`
/// renders, the checks' findings of them, and the gain a preview is played at, worked out once and from all of it.
final class PulseDesignRenderingTests: XCTestCase {
    func testTheSamplesAreThePatternsOwnRender() {
        for preset in PulseDesign.presets {
            XCTAssertEqual(PulseDesignRendering.render(preset.design, ruleGainDB: 0).samples, preset.design.render(), preset.id)
        }
    }

    func testTheFindingsAreTheChecksOfThoseSamples() {
        for design in [PulseDesign.steadyBeeps, .doubleTap, .longTone] {
            let rendered = PulseDesignRendering.render(design, ruleGainDB: 0)
            XCTAssertEqual(rendered.findings, SoundChecks.findings(in: design.render()))
        }
        let short = PulseDesignRendering.render(PulseDesign(pitchHz: 880, pulseSeconds: 0.08, gapSeconds: 0, count: 1), ruleGainDB: 0)
        XCTAssertEqual(short.findings.map(\.kind), [.tooShort])
    }

    func testThePreviewGainIsWhatTheWholeWouldBeGivenAsAnAlertWithTheAlertsOwnGainInIt() {
        let design = PulseDesign.steadyBeeps
        for gain in [-12.0, 0, 6] {
            let rendered = PulseDesignRendering.render(design, ruleGainDB: gain)
            XCTAssertEqual(rendered.previewGainDB, Loudness.appliedGainDB(forPeak: design.render().peak, ruleGainDB: gain), "\(gain)")
            XCTAssertTrue(rendered.canBeHeard)
        }
        XCTAssertNotEqual(PulseDesignRendering.render(design, ruleGainDB: 0).previewGainDB,
                          PulseDesignRendering.render(design, ruleGainDB: 6).previewGainDB,
                          "the alert's gain is in it")
    }

    func testTheSameResultComesBackForTheSameValues() {
        XCTAssertEqual(PulseDesignRendering.render(.twoTone, ruleGainDB: 3), PulseDesignRendering.render(.twoTone, ruleGainDB: 3))
    }
}
