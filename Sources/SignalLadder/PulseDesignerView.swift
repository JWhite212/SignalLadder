// Sources/SignalLadder/PulseDesignerView.swift
import NotificationCore
import SwiftUI

/// The sheet that makes a sound from a pattern of pulses (sound editor phase 2 plan, Task 5): the pattern's pitch,
/// second pitch, pulse length, gap and count, what it comes to, what the checks and the pitches' advice say of it, the
/// name it will be made under, and the buttons that make the pattern more urgent, play it, cancel and make it.
///
/// Thin by design, and held to it: this file may hold no word of its own (the strict list in `ViewLiteralsTests`), so
/// every label and sentence is `PulseDesignText`'s or the editors', and what is on and what is off is
/// `PulseDesignControls`' and `PulseDesignerState`'s. It is laid out as the sound editor's window is, with the same
/// spacing and the same styles, and follows the system's light or dark. Make is the default button, and so Return, and
/// Cancel is the cancel action, and so Escape; neither is left on while a make is under way, since a make that is
/// closed over would give a sound that no alert names.
struct PulseDesignerView: View {
    @ObservedObject var model: PulseDesignerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(PulseDesignText.title).font(.headline)
            starting
            pitches
            lengths
            readouts
            Text(PulseDesignText.levelNote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            notes
            checks
            naming
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            buttons
        }
        .padding(20)
        .frame(minWidth: 520, idealWidth: 560, maxWidth: .infinity, alignment: .topLeading)
        .interactiveDismissDisabled(model.isMaking)
        .task { await model.open() }
        .onDisappear { model.sheetClosed() }
    }

    // MARK: - The pattern

    /// A pattern to start from, which the step of the ladder the sheet was opened from steps as it opens on one, and the
    /// button that steps what is chosen to a more urgent one.
    private var starting: some View {
        HStack(spacing: 10) {
            Menu(PulseDesignText.presetLabel) {
                ForEach(PulseDesign.presets, id: \.id) { preset in
                    Button(PulseDesignText.presetName(preset)) { model.choose(preset) }
                }
            }
            .fixedSize()
            Button(PulseDesignText.moreUrgent) { model.makeMoreUrgent() }
        }
    }

    private var pitches: some View {
        let design = model.state.design
        return VStack(alignment: .leading, spacing: 8) {
            sliderRow(PulseDesignText.pitchLabel, accessibilityLabel: PulseDesignText.pitchAccessibilityLabel,
                      value: Binding(get: { design.pitchHz }, set: { model.setPitchHz($0) }),
                      range: PulseDesign.Limits.pitchHz, step: PulseDesignerState.Steps.pitchHz,
                      said: PulseDesignText.pitchValue(design.pitchHz))
            Toggle(PulseDesignText.secondPitchSwitchLabel,
                   isOn: Binding(get: { model.state.hasSecondPitch }, set: { model.setSecondPitchOn($0) }))
                .toggleStyle(.checkbox)
            if let second = design.secondPitchHz {
                sliderRow(PulseDesignText.secondPitchLabel,
                          accessibilityLabel: PulseDesignText.secondPitchAccessibilityLabel,
                          value: Binding(get: { second }, set: { model.setSecondPitchHz($0) }),
                          range: PulseDesign.Limits.pitchHz, step: PulseDesignerState.Steps.pitchHz,
                          said: PulseDesignText.secondPitchValue(second))
            }
        }
    }

    private var lengths: some View {
        let design = model.state.design
        return VStack(alignment: .leading, spacing: 8) {
            sliderRow(PulseDesignText.pulseLengthLabel, accessibilityLabel: PulseDesignText.pulseLengthAccessibilityLabel,
                      value: Binding(get: { design.pulseSeconds }, set: { model.setPulseSeconds($0) }),
                      range: PulseDesign.Limits.pulseSeconds, step: PulseDesignerState.Steps.seconds,
                      said: PulseDesignText.pulseLengthValue(design.pulseSeconds))
            sliderRow(PulseDesignText.gapLabel, accessibilityLabel: PulseDesignText.gapAccessibilityLabel,
                      value: Binding(get: { design.gapSeconds }, set: { model.setGapSeconds($0) }),
                      range: PulseDesign.Limits.gapSeconds, step: PulseDesignerState.Steps.seconds,
                      said: PulseDesignText.gapValue(design.gapSeconds))
            // A stepper says its value to VoiceOver as a bare number, so it is given its value in its unit.
            HStack(spacing: 10) {
                Stepper(PulseDesignText.countLabel,
                        value: Binding(get: { model.state.askedCount }, set: { model.setAskedCount($0) }),
                        in: PulseDesign.Limits.count)
                    .accessibilityLabel(PulseDesignText.countAccessibilityLabel)
                    .accessibilityValue(PulseDesignText.countValue(model.state.askedCount))
                Text(PulseDesignText.countValue(model.state.askedCount))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// One control of the pattern: its word, a slider that says what it is for and its value in its unit to VoiceOver,
    /// and the value as it is set.
    private func sliderRow(_ label: String, accessibilityLabel: String, value: Binding<Double>,
                           range: ClosedRange<Double>, step: Double, said: String) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .accessibilityHidden(true)
                .frame(width: 140, alignment: .leading)
            Slider(value: value, in: range, step: step)
                .frame(maxWidth: 260)
                .accessibilityLabel(accessibilityLabel)
                .accessibilityValue(said)
            Text(said)
                .monospacedDigit()
                .frame(width: 130, alignment: .trailing)
        }
    }

    // MARK: - What it comes to

    private var readouts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(PulseDesignText.lengthLine(frames: model.state.design.frameCount))
                .font(.mono(.callout))
                .foregroundStyle(.secondary)
            if let lowered = model.state.loweredCount {
                Text(PulseDesignText.countLowered(to: lowered))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What is said of the pitches, which only advises, and what is said while a preview plays and the Mac is muted.
    @ViewBuilder
    private var notes: some View {
        ForEach(PulseDesignText.advice(for: model.state.design), id: \.self) { sentence in
            Label(sentence, systemImage: "info.circle")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
        if model.isPlaying && model.outputIsSilent {
            Label(PulseDesignText.outputSilentNote, systemImage: "speaker.slash").font(.callout)
        }
    }

    /// What the checks say of the pattern. Only what stops a make is drawn as a fault, and the rest advise, as the
    /// sound editor draws them; none has a press to mend it, since the mend is a different pattern.
    @ViewBuilder
    private var checks: some View {
        ForEach(model.controls.findings, id: \.kind) { finding in
            Label(PulseDesignText.sentence(for: finding),
                  systemImage: finding.blocksSaving ? "exclamationmark.triangle" : "info.circle")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .faultOutlined(when: finding.blocksSaving)
        }
    }

    // MARK: - The name

    /// The name the sound is made under, with what is wrong with it when something is. Return in the field makes the
    /// sound, as Return does in the sound editor's.
    private var naming: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(PulseDesignText.nameLabel)
                    .accessibilityHidden(true)
                TextField(PulseDesignText.nameLabel,
                          text: Binding(get: { model.state.typedName }, set: { model.setTypedName($0) }))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                    .accessibilityLabel(PulseDesignText.nameLabel)
                    .onSubmit { make() }
            }
            if let note = model.controls.nameNote {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - The buttons

    private var buttons: some View {
        let controls = model.controls
        return HStack(spacing: 10) {
            Button { model.togglePlayback() } label: {
                Label(model.isPlaying ? PulseDesignText.stop : PulseDesignText.play,
                      systemImage: model.isPlaying ? "stop.fill" : "play.fill")
            }
            .disabled(!controls.canPlay)
            Spacer()
            Button(PulseDesignText.cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .disabled(model.isMaking)
            Button(model.isMaking ? PulseDesignText.making : PulseDesignText.make) { make() }
                .keyboardShortcut(.defaultAction)
                .disabled(!controls.canMake)
        }
    }

    /// Makes the sound, and closes the sheet when it was made.
    private func make() {
        Task { if await model.make() { dismiss() } }
    }
}
