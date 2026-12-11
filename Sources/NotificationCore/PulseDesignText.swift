// Sources/NotificationCore/PulseDesignText.swift
import Foundation

/// Every word the sheet that makes a sound shows or says (sound editor phase 2 plan, Task 4), worded here where it
/// is tested, as `SoundEditorText` words the editor's window.
///
/// The sheet holds no sentence of its own. A word that the editor already has is that word and not a second one:
/// Play, Stop and Cancel, the Name label, the line that gives a length, the sentence for a preview that an alert
/// sounding has refused and what is said of a name. A sentence about a number says the number the pattern is
/// held to, read from `PulseDesign.Limits`, so setting a threshold by ear changes what the sheet says and not only
/// what it does. Nothing says "frame", "render" or any other word that belongs to the code: a person makes a
/// sound out of pulses, in hertz, milliseconds and seconds.
public enum PulseDesignText {
    // MARK: - The sheet

    public static let title = "Make a Sound"

    /// Beside the list of patterns to start from.
    public static let presetLabel = "Start from"

    /// Said once under the controls, and what the plan's Ruling 5 says: the player brings every sound to one peak,
    /// so a sound that is only louder would be the same alert, and what can differ is the pattern.
    public static let levelNote = "Every sound plays at the same level, so how urgent it is lies in the pattern: "
        + "a shorter gap, a higher pitch or more pulses, and not a louder sound."

    /// The button beside Add Sound… in a rule's alert that opens the sheet.
    public static let makeSoundButton = "Make a Sound…"

    /// What a sound made in the sheet is called before the step's word and a number are put after it: "Pulse",
    /// "Pulse repeat". It is a name every check on a name passes, which a test keeps.
    public static let baseName = "Pulse"

    /// What a sound made of more than the pattern is called before the step's word and a number: "Joined",
    /// "Joined repeat". A name every check on a name passes, which a test keeps.
    public static let joinedBaseName = "Joined"

    /// Steps the pattern to a more urgent one, as the later steps of a ladder open on.
    public static let moreUrgent = "More urgent"

    /// The name field's label, which is the editor's own.
    public static let nameLabel = SoundEditorText.nameLabel

    // MARK: - The controls

    public static let pitchLabel = "Pitch"
    public static let secondPitchLabel = "Second pitch"
    public static let pulseLengthLabel = "Pulse length"
    public static let gapLabel = "Gap between pulses"
    public static let countLabel = "Pulses"

    /// What VoiceOver calls each control. The visible label is short because the value is beside it; these say
    /// what the control is for and in what it is measured.
    public static let pitchAccessibilityLabel = "Pitch of each pulse, in hertz"
    public static let secondPitchAccessibilityLabel = "Pitch of every other pulse, in hertz"
    public static let pulseLengthAccessibilityLabel = "How long each pulse lasts"
    public static let gapAccessibilityLabel = "How long the silence between two pulses lasts"
    public static let countAccessibilityLabel = "How many pulses there are"

    /// The switch that gives every other pulse a pitch of its own.
    public static let secondPitchSwitchLabel = "Use a second pitch"

    /// The second pitch's value when it is off.
    public static let secondPitchOff = "Off"

    /// The pitch as it is set: "880 hertz".
    public static func pitchValue(_ hertz: Double) -> String {
        "\(NumberText.plain(hertz.rounded())) hertz"
    }

    /// The second pitch as it is set: a pitch, or "Off" for none.
    public static func secondPitchValue(_ hertz: Double?) -> String {
        hertz.map(pitchValue) ?? secondPitchOff
    }

    /// A pulse's length as it is set: "150 milliseconds", or "1.5 seconds" from a second up.
    public static func pulseLengthValue(_ seconds: Double) -> String { duration(seconds) }

    /// The gap as it is set, in the same units as a pulse, and "no gap" for none.
    public static func gapValue(_ seconds: Double) -> String {
        seconds > 0 ? duration(seconds) : "no gap"
    }

    /// How many pulses there are: "3 pulses", "1 pulse".
    public static func countValue(_ count: Int) -> String { "\(count) pulse\(count == 1 ? "" : "s")" }

    /// A time in milliseconds when it is under a second and in seconds from then on, to hundredths: "80 milliseconds",
    /// "1 millisecond", "1 second", "1.25 seconds".
    private static func duration(_ seconds: Double) -> String {
        let milliseconds = (seconds * 1000).rounded()
        if milliseconds < 1000 {
            let text = NumberText.plain(milliseconds)
            return "\(text) millisecond\(text == "1" ? "" : "s")"
        }
        let text = NumberText.plain((milliseconds / 10).rounded() / 100)
        return "\(text) second\(text == "1" ? "" : "s")"
    }

    // MARK: - The parts

    /// Above the list of parts.
    public static let partsLabel = "Parts"

    /// Said once under the list: what a join is, and that it is never a layer (Ruling 4).
    public static let partsNote = "The parts play one after another, brought to the same level, "
        + "though a part that is nearly silent stays quieter. Nothing plays over anything else."

    /// What the sheet's own pattern is called in the list.
    public static let patternPartName = "This pattern"

    /// What a part is called in the list: the pattern, a sound by its name, or a silence with its length.
    public static func partName(_ part: SoundJoin.Part) -> String {
        switch part {
        case .pattern: return patternPartName
        case .sound(let name): return name
        case .silence(let seconds): return "Silence, \(duration(seconds))"
        case .word(let spoken): return "“\(spoken.text)”, spoken by \(spoken.voiceName)"
        }
    }

    // MARK: - A spoken word (Task 8)

    /// The field a word is typed in, what it shows while it is empty, and what VoiceOver calls it.
    public static let wordLabel = "Word"
    public static let wordPrompt = "A word or a short phrase"
    public static var wordAccessibilityLabel: String {
        "A word or short phrase to speak as a part, \(SoundWord.Limits.mostCharacters) characters at most"
    }

    /// The menu of voices, and the button that speaks the word and adds it.
    public static let wordVoiceLabel = "Voice"
    public static let addWord = "Add Word"

    /// Said under the field: what becomes of the word (Ruling 13).
    public static let wordNote = "The word is spoken once, now, and kept as sound. What you type is not kept, "
        + "and the sound needs no voice afterwards."

    /// Said while a word is being spoken to be a part. The word is not said back.
    public static let speakingWord = "Speaking the word…"

    /// Said when the Mac has no voice to speak with.
    public static let noVoices = "This Mac has no voice installed, so a word cannot be added."

    /// Why what is typed cannot be spoken, said beside the field, or nil when it can be or nothing is typed yet.
    public static func wordProblem(_ typed: String) -> String? {
        guard case .failure(.tooManyCharacters) = SoundWord.text(typed) else { return nil }
        return "A spoken part is \(SoundWord.Limits.mostCharacters) characters at most. A longer line is what a rule’s own speech is for."
    }

    /// Why a word was not added as a part. The word is not said back, nothing was written, and the list is as it was.
    public static func wordNotAdded(_ failure: SoundWord.Failure) -> String {
        switch failure {
        case .empty:
            return "Type a word to add."
        case .tooManyCharacters:
            return "A spoken part is \(SoundWord.Limits.mostCharacters) characters at most, so the word was not added."
        case .alertPlaying:
            return "An alert is playing, so the word was not spoken. Try again when it has finished."
        case .voiceMissing:
            return "That voice is no longer installed, so the word was not added. Choose another voice."
        case .voiceUnplayable:
            return "That voice’s sound cannot be used here, so the word was not added. Choose another voice."
        case .timedOut:
            return "The voice did not finish speaking in time, so the word was not added. Try again."
        case .tooLong:
            let text = NumberText.plain(SoundWord.Limits.mostSeconds)
            return "The word took more than \(text) seconds to say, so it was not added."
        case .silent:
            return "The voice said nothing that would be heard, so the word was not added. Try another voice."
        }
    }

    /// The menu that adds a sound as a part, and the two headings its sounds are under.
    public static let addSound = "Add Sound"
    public static let yourSounds = "Your sounds"
    public static let macOSSounds = "macOS sounds"
    public static let addSilence = "Add Silence"
    public static let addPattern = "Add Pattern"

    /// What VoiceOver calls the three buttons of a part, which are drawn as symbols, and what their help says.
    /// Each says which part by its place as well as its name, since a sound may be a part twice and two silences
    /// may be the same length, and a name alone would not tell their rows apart.
    public static func moveUp(_ part: SoundJoin.Part, position: Int, of count: Int) -> String {
        "Move \(placed(part, position, count)), earlier"
    }

    public static func moveDown(_ part: SoundJoin.Part, position: Int, of count: Int) -> String {
        "Move \(placed(part, position, count)), later"
    }

    public static func remove(_ part: SoundJoin.Part, position: Int, of count: Int) -> String {
        "Remove \(placed(part, position, count))"
    }

    /// What VoiceOver calls the control that sets a silence's length, with the silence's place.
    public static func silenceLengthAccessibilityLabel(position: Int, of count: Int) -> String {
        "Length of the silence that is part \(position) of \(count)"
    }

    /// A part with its place: "Glass, part 2 of 4".
    private static func placed(_ part: SoundJoin.Part, _ position: Int, _ count: Int) -> String {
        "\(partName(part)), part \(position) of \(count)"
    }

    /// A silence's length as it is set.
    public static func silenceValue(_ seconds: Double) -> String { duration(seconds) }

    /// Said when no more parts may be added.
    public static var partsFull: String { "A sound has \(SoundJoin.Limits.mostParts) parts at most." }

    /// Said while a sound that was added is being read.
    public static func readingPart(_ name: String) -> String { "Reading “\(name)”…" }

    /// Said when the pattern is not one of the parts, beside its controls, which are then off.
    public static let patternNotAPart = "The pattern is not one of the parts. Add it to change it."

    /// Why a sound was not added as a part. Nothing was written, and the list is as it was.
    public static func partNotAdded(_ name: String, _ failure: SoundPartFailure) -> String {
        switch failure {
        case .gone:
            return "“\(name)” cannot be found, so it was not added."
        case .tooLong:
            return "“\(name)” is longer than \(longestSecondsText), so it was not added."
        case .unreadable(let reason):
            guard !reason.isEmpty else { return "“\(name)” could not be read, so it was not added." }
            return sentence("“\(name)” could not be read, so it was not added: \(reason)")
        }
    }

    /// Why the parts do not come to a sound, which is said in place of a length and stops Play and Make.
    public static func joinFailure(_ failure: PulseJoinFailure, parts: [SoundJoin.Part]) -> String {
        func name(_ index: Int) -> String { parts.indices.contains(index) ? partName(parts[index]) : "A part" }
        switch failure {
        case .notRead(let sound):
            guard !sound.isEmpty else { return "A word has not been spoken, so it cannot be a part. Remove it." }
            return "“\(sound)” has not been read, so it cannot be a part. Remove it."
        case .join(.noParts):
            return "There are no parts. Add one to make a sound."
        case .join(.onlySilence):
            return "Every part is a silence, so there is nothing to hear. Add a sound or the pattern."
        case .join(.nothingToHear(let part)):
            return "There is nothing to hear in “\(name(part))”, so it cannot be a part. Remove it."
        case .join(.notANumber(let part)):
            return "“\(name(part))” could not be read as sound, so it cannot be a part. Remove it."
        case .join(.tooLong(let frames)):
            let came = NumberText.plain((SampleBuffer.seconds(frames: frames) * 10).rounded(.up) / 10)
            return "The parts come to \(came) seconds, and a sound may be \(longestSecondsText) at most. "
                + "Remove a part or shorten a silence."
        }
    }

    /// The longest a sound may be, as it is said: "30 seconds".
    private static var longestSecondsText: String {
        let text = NumberText.plain(SampleBuffer.seconds(frames: SoundJoin.Limits.longestFrames))
        return "\(text) second\(text == "1" ? "" : "s")"
    }

    // MARK: - What it comes to

    /// The whole length of the pattern: "Length: 1.2 seconds". The editor's own line, since it is the same thing said.
    public static func lengthLine(frames: Int) -> String { SoundEditorText.lengthReadout(frames: frames) }

    /// Said when the pattern chosen would be longer than a sound may be, and so has fewer pulses than were asked for.
    public static func countLowered(to count: Int) -> String {
        let longest = SampleBuffer.seconds(frames: PulseDesign.Limits.longestFrames)
        let text = NumberText.plain(longest)
        return "The number of pulses was lowered to \(countValue(count)) to keep the sound to \(text) second\(text == "1" ? "" : "s")."
    }

    // MARK: - Advice

    /// Said for a pitch under `PulseDesign.Limits.adviseLowPitchBelowHz`. Advice, not a stop.
    public static var lowPitchAdvice: String {
        "Below \(pitchValue(PulseDesign.Limits.adviseLowPitchBelowHz)) a laptop's speakers play little of a tone, "
            + "so it may be hard to hear."
    }

    /// Said for a pitch over `PulseDesign.Limits.adviseHighPitchAboveHz`. Advice, not a stop.
    public static var highPitchAdvice: String {
        "Above \(pitchValue(PulseDesign.Limits.adviseHighPitchAboveHz)) a tone is shrill, "
            + "and some people will not hear it well."
    }

    /// What to say of a pitch: the advice for a pitch under or over its thresholds, and nil between them.
    public static func pitchAdvice(forHz hertz: Double) -> String? {
        if hertz < PulseDesign.Limits.adviseLowPitchBelowHz { return lowPitchAdvice }
        if hertz > PulseDesign.Limits.adviseHighPitchAboveHz { return highPitchAdvice }
        return nil
    }

    /// What to say of a pattern's pitches, each sentence once, in the order the pitches are heard.
    public static func advice(for design: PulseDesign) -> [String] {
        var sentences: [String] = []
        for hertz in [design.pitchHz] + (design.secondPitchHz.map { [$0] } ?? []) {
            if let sentence = pitchAdvice(forHz: hertz), !sentences.contains(sentence) { sentences.append(sentence) }
        }
        return sentences
    }

    // MARK: - The patterns to start from

    /// What each preset is called, by its id. A preset with no entry here is shown under the name it has in code,
    /// which a test keeps from happening.
    private static let presetWords: [String: String] = [
        "steady-beeps": "Steady beeps",
        "double-tap": "Double tap",
        "two-tone": "Two tones",
        "low-pulses": "Low pulses",
        "rapid-run": "Rapid run",
        "long-tone": "One long tone",
    ]

    public static func presetName(_ preset: PulseDesign.Preset) -> String {
        presetWords[preset.id] ?? preset.name
    }

    /// Whether a preset has a name of its own here and does not fall back on the one it has in code.
    static func hasPresetName(_ preset: PulseDesign.Preset) -> Bool { presetWords[preset.id] != nil }

    // MARK: - The names of the tiers

    /// The word a sound made for a later step of a rule's ladder carries after the name, so that a made sound says
    /// which step it is for: "Pulse repeat", "Pulse final". The first alert's has none.
    public static func tierWord(for role: AlertEditing.Role) -> String? {
        switch role {
        case .first: return nil
        case .repeating: return "repeat"
        case .final: return "final"
        }
    }

    // MARK: - The buttons

    public static let play = SoundEditorText.Command.play.title
    public static let stop = SoundEditorText.Command.stop.title
    public static let make = "Make"
    /// The Make button while a make is under way.
    public static let making = "Making…"
    public static let cancel = EditorText.cancel

    /// Said when Play is pressed while an alert is sounding. The editor's sentence, since it is the same refusal.
    public static let previewRefused = SoundEditorText.previewRefused

    /// Said when Play was pressed and the preview could not be played for another reason, and when there is nothing
    /// to hear in the pattern. The editor's sentences, since they are the same things said.
    public static let previewFailed = SoundEditorText.previewFailed
    public static let previewSilent = SoundEditorText.previewSilent

    /// Said under the pattern while a preview plays and the Mac's sound is muted or at nothing: the rule editor's line.
    public static let outputSilentNote = EditorText.outputSilentNote

    /// What the checks say of the pattern, in the editor's words for each finding.
    public static func sentence(for finding: SoundFinding) -> String { SoundEditorText.sentence(for: finding) }

    // MARK: - When a make fails

    /// Why a sound was not made, as a sentence. A make never replaces a sound, so none of these points to saving
    /// over one, and none names a step of the work: only what a person can do about it. By a switch with no default,
    /// so a way of failing that is given a case is a build that fails and not one that is never worded.
    public static func makeFailure(_ failure: SoundSaveFailure) -> String {
        let longest = SampleBuffer.seconds(frames: SoundRecipe.savableFrames)
        let seconds = NumberText.plain(longest)
        switch failure {
        case .badName:
            return "That name cannot be used for a sound. Choose another."
        case .systemSound(let name):
            return SoundEditorText.nameProblem(.macOSSound(name))
        case .alreadyExists(let name):
            return SoundEditorText.nameInUse(name, replaceable: false)
        case .cannotSetAside(let name):
            return "Making a sound never replaces one, and “\(name)” is a sound you already have. Choose another name."
        case .silent:
            return "There is nothing to hear in it, so it was not made."
        case .tooLong:
            return "It is longer than \(seconds) second\(seconds == "1" ? "" : "s"), so it was not made."
        case .sourceChanged:
            return "The sound changed while it was being made, so it was not kept. Try again."
        case .unreadable(let reason):
            return sentence("The sound that was made could not be read back, so it was not kept: \(reason)")
        case .couldNotWrite(let reason):
            guard let reason, !reason.isEmpty else { return "The sound could not be written, so it was not made." }
            return sentence("The sound could not be written, so it was not made: \(reason)")
        }
    }

    /// `text` as a sentence: with a full stop unless it already ends one.
    private static func sentence(_ text: String) -> String {
        guard let last = text.last else { return text }
        return ".!?".contains(last) ? text : text + "."
    }
}
