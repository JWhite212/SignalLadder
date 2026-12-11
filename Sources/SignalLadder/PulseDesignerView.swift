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
    /// The field a word is typed in has the keyboard: Return then adds the word, and does not make the sound.
    @FocusState private var wordHasFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(PulseDesignText.title).font(.headline)
            parts
            Group {
                starting
                pitches
                lengths
            }
            .disabled(!model.state.parts.hasPattern)
            if !model.state.parts.hasPattern {
                Text(PulseDesignText.patternNotAPart)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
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

    // MARK: - The parts

    /// The parts the sound is made of, in order, and the buttons that add one (Task 7). The pattern alone is the sheet
    /// as it was. Each row names its part and has a press to move it earlier, to move it later and to remove it; a
    /// silence has its length beside it.
    private var parts: some View {
        let list = model.state.parts
        let offered = model.offeredSounds
        return VStack(alignment: .leading, spacing: 6) {
            Text(PulseDesignText.partsLabel).font(.subheadline.weight(.semibold))
            ForEach(list.entries) { entry in
                partRow(entry, in: list)
            }
            HStack(spacing: 10) {
                Menu(PulseDesignText.addSound) {
                    if !offered.own.isEmpty {
                        Section(PulseDesignText.yourSounds) {
                            ForEach(offered.own, id: \.self) { name in
                                Button(PulseDesignText.partName(.sound(name))) { model.addSound(name) }
                            }
                        }
                    }
                    if !offered.macOS.isEmpty {
                        Section(PulseDesignText.macOSSounds) {
                            ForEach(offered.macOS, id: \.self) { name in
                                Button(PulseDesignText.partName(.sound(name))) { model.addSound(name) }
                            }
                        }
                    }
                }
                .fixedSize()
                .disabled(!model.canAddSound)
                Button(PulseDesignText.addSilence) { model.addSilence() }
                    .disabled(!model.canAddPart)
                if !list.hasPattern {
                    Button(PulseDesignText.addPattern) { model.addPattern() }
                        .disabled(!model.canAddPart)
                }
            }
            word
            if let reading = model.readingPart {
                Text(PulseDesignText.readingPart(reading))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if model.isSpeakingWord {
                Text(PulseDesignText.speakingWord)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if !list.canAdd {
                Text(PulseDesignText.partsFull)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if !list.isPatternAlone {
                Text(PulseDesignText.partsNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// A word to speak as a part (Task 8): the field it is typed in, the voice that speaks it and the button that has
    /// it spoken, once, and adds what was spoken. Return in the field adds the word.
    @ViewBuilder
    private var word: some View {
        if model.voices.isEmpty {
            Text(PulseDesignText.noVoices)
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            HStack(spacing: 10) {
                Text(PulseDesignText.wordLabel)
                    .accessibilityHidden(true)
                TextField(PulseDesignText.wordPrompt,
                          text: Binding(get: { model.typedWord }, set: { model.setTypedWord($0) }))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 180)
                    .accessibilityLabel(PulseDesignText.wordAccessibilityLabel)
                    .focused($wordHasFocus)
                    // A field with the keyboard takes Return before the default button does (seen in the app), so with
                    // nothing typed here Return makes the sound from this field too.
                    .onSubmit { if model.typedWord.isEmpty { make() } else { model.addWord() } }
                Picker(PulseDesignText.wordVoiceLabel,
                       selection: Binding(get: { model.wordVoice }, set: { model.setWordVoice($0) })) {
                    ForEach(model.voices) { Text(EditorText.voiceChoice(name: $0.name, language: $0.language)).tag($0.id) }
                }
                .fixedSize()
                Button(PulseDesignText.addWord) { model.addWord() }
                    .disabled(!model.canAddWord)
            }
            if let sentence = model.wordProblem {
                Text(sentence)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(PulseDesignText.wordNote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func partRow(_ entry: SoundJoinParts.Entry, in list: SoundJoinParts) -> some View {
        let place = list.position(of: entry.id) ?? 1
        let count = list.entries.count
        return HStack(spacing: 8) {
            Text(PulseDesignText.partName(entry.part))
                .frame(maxWidth: .infinity, alignment: .leading)
            if let seconds = entry.part.silenceSeconds {
                // A stepper says its value to VoiceOver as a bare number, so it is given its value in its unit.
                // Its label is not drawn, and is what VoiceOver calls it: a second name given beside it is read after it.
                Stepper(PulseDesignText.silenceLengthAccessibilityLabel(position: place, of: count),
                        value: Binding(get: { seconds }, set: { model.setSilenceSeconds($0, for: entry.id) }),
                        in: SoundJoin.Limits.silenceSeconds, step: SoundJoin.Limits.silenceStepSeconds)
                    .labelsHidden()
                    .accessibilityValue(PulseDesignText.silenceValue(seconds))
            }
            Button { model.movePartUp(entry.id) } label: { Image(systemName: "chevron.up") }
                .accessibilityLabel(PulseDesignText.moveUp(entry.part, position: place, of: count))
                .help(PulseDesignText.moveUp(entry.part, position: place, of: count))
                .disabled(!list.canMoveUp(entry.id))
            Button { model.movePartDown(entry.id) } label: { Image(systemName: "chevron.down") }
                .accessibilityLabel(PulseDesignText.moveDown(entry.part, position: place, of: count))
                .help(PulseDesignText.moveDown(entry.part, position: place, of: count))
                .disabled(!list.canMoveDown(entry.id))
            Button { model.removePart(entry.id) } label: { Image(systemName: "minus.circle") }
                .accessibilityLabel(PulseDesignText.remove(entry.part, position: place, of: count))
                .help(PulseDesignText.remove(entry.part, position: place, of: count))
        }
        .frame(maxWidth: 420)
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
            if let frames = model.lengthFrames {
                Text(PulseDesignText.lengthLine(frames: frames))
                    .font(.mono(.callout))
                    .foregroundStyle(.secondary)
            }
            if let sentence = model.joinProblem {
                Label(sentence, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .faultOutlined(when: true)
            }
            if model.state.parts.hasPattern, let lowered = model.state.loweredCount {
                Text(PulseDesignText.countLowered(to: lowered))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What is said of the pitches, which only advises, and what is said while a preview plays and the Mac is muted.
    @ViewBuilder
    private var notes: some View {
        // What is said of the pattern's pitches is said only while the pattern is a part of the sound.
        if model.state.parts.hasPattern {
            ForEach(PulseDesignText.advice(for: model.state.design), id: \.self) { sentence in
                Label(sentence, systemImage: "info.circle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
                // Not the default while a word is being typed: a button's shortcut is met before a field's own, and
                // Return there is for the word. With nothing typed there, Return makes the sound as ever.
                .keyboardShortcut(wordHasFocus && !model.typedWord.isEmpty ? nil : .defaultAction)
                .disabled(!controls.canMake)
        }
    }

    /// Makes the sound, and closes the sheet when it was made.
    private func make() {
        Task { if await model.make() { dismiss() } }
    }
}
