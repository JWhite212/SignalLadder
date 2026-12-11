// Sources/SignalLadder/PulseDesignerModel.swift
import AlertAudio
import Combine
import Foundation
import NotificationCore
import SwiftUI

/// What the sheet that makes a sound shows and does (sound editor phase 2 plan, Rulings 2, 5, 8 and 9, and Task 5): a
/// pattern of pulses is chosen, rendered, checked, played and made into a sound.
///
/// **It decides nothing.** What the pattern opens on for a step of the ladder, how a change to it is made and the count
/// that was asked for kept, and whether the name follows the suggestion, is `PulseDesignerState`; what a render comes to
/// is `PulseDesignRendering`; which result is taken is `SoundRenderTickets`; what a press of Play asks the player for is
/// `SoundPreviewPlan`; what is on and what is off is `PulseDesignControls`; and every sentence is `PulseDesignText`'s.
/// This reads, hands on and shows.
///
/// **It renders nothing itself, and nothing slow runs on the main actor** (Ruling 9). A render is a loop over at most
/// 30 seconds of samples, and a make writes and decodes a whole file, so each is done in a detached task over values
/// only and comes back under the number it was asked for. Only the newest is taken: a result that is not is dropped.
///
/// **A preview is a test, and never an alert** (Ruling 8). It is played through `AlertPlayer.testBuffer`, at the gain
/// the pattern would be given as an alert, which is refused while an alert plays and which an alert's start ends. The
/// one call is in `play()`, and the one way a preview is stopped is `stop()`. This never sets an alert off, speaks, or
/// asks the player to forget or prepare anything: a sound that is made is new, and the player holds none of that name. A
/// change to the pattern stops a preview that is playing, as an edit does in the editor, and it is not played again
/// until Play is pressed.
///
/// **A sound that is a part is read before it is one** (Task 7). `SoundPartReader` reads it, off the main actor, and
/// only a sound that was read is added to the list, so the list never holds a part that cannot be joined and a sound
/// that is gone or too long is said so and changes nothing. What was read is kept for as long as the sheet is open,
/// and nothing is written by a read. The join itself is `SoundJoin`'s, inside the one render.
///
/// **A word that is a part is spoken before it is one** (Task 8, Ruling 13). The player speaks it once, silently, on a
/// synthesizer of its own, and this holds none; what comes back is trimmed and levelled by `SoundWord` and kept as
/// samples for as long as the sheet is open. What was typed names the row and is cleared from the field; it is
/// written nowhere and logged nowhere, and a failure is said without it.
///
/// **A make is the one install, and never replaces** (Rulings 1 and 2). It is `SoundMaker`'s, run off the main actor;
/// what it was given is the samples that were last rendered, which is the pattern as the controls say it is, since
/// Make is off while a render is under way. A failure is said in `PulseDesignText`'s words and the sheet stays open.
@MainActor
final class PulseDesignerModel: ObservableObject {
    /// The step of a rule's ladder the sheet was opened from.
    let role: AlertEditing.Role
    /// The gain of the alert the sheet was opened from, in decibels, which a preview is played with as an alert is.
    let ruleGainDB: Double
    /// Told the name a make gave the sound, so that the alert it was opened from can name it, as adding a sound does.
    let onMade: (String) -> Void

    private let library: SoundLibrary
    private let player: AlertPlayer
    /// The voices a word may be spoken with, as the rule editor lists them.
    let voices: [RuleEditorModel.Voice]

    /// The pattern, the count asked for and the name typed.
    @Published private(set) var state: PulseDesignerState
    /// The last render that finished, which is what is checked, played and made.
    @Published private(set) var rendered: PulseDesignRendered?
    /// A render of the last change is under way, so what is shown of the findings is of the one before it. True until
    /// the first has finished.
    @Published private(set) var isRendering = true
    @Published private(set) var isMaking = false
    @Published private(set) var isPlaying = false
    /// A preview was refused or could not be played, or a make failed: the sentence that says so.
    @Published private(set) var message: String?
    /// The Mac's output was muted or at zero when the preview began.
    @Published private(set) var outputIsSilent = false
    /// The names of the user's own sounds and of macOS's, as they were last listed: what the verdict on a name is
    /// worked out against.
    @Published private(set) var ownSounds: Set<String> = []
    @Published private(set) var macOSSounds: Set<String> = []
    /// Why the parts do not come to a sound, as a sentence: nil when they do.
    @Published private(set) var joinProblem: String?
    /// The sound that was chosen to be a part and is being read.
    @Published private(set) var readingPart: String?

    /// What is typed in the field a word is spoken from, and the voice chosen to speak it.
    @Published private(set) var typedWord = ""
    @Published private(set) var wordVoice: String
    /// A word is being spoken to be a part.
    @Published private(set) var isSpeakingWord = false

    /// The sounds that are parts, as they were read, by name.
    private var partSounds: [String: SampleBuffer] = [:]
    private var readTickets = SoundRenderTickets()
    /// The words that are parts, as they were spoken, each under its part's number.
    private var partWords: [Int: SampleBuffer] = [:]
    private var wordTickets = SoundRenderTickets()

    private var renderTickets = SoundRenderTickets()
    private var makeTickets = SoundRenderTickets()
    private var ticker: Task<Void, Never>?
    private var isClosed = false

    /// How often the preview is asked whether it is still playing.
    private static let tick = Duration.milliseconds(100)

    init(role: AlertEditing.Role, ruleGainDB: Double, library: SoundLibrary, player: AlertPlayer,
         voices: [RuleEditorModel.Voice] = [], startingVoice: String = "", onMade: @escaping (String) -> Void) {
        self.voices = voices
        wordVoice = startingVoice
        self.role = role
        self.ruleGainDB = ruleGainDB
        self.library = library
        self.player = player
        self.onMade = onMade
        state = PulseDesignerState(role: role)
    }

    // MARK: - What the sheet asks of it

    /// What is on and what is off, from what is typed, what the folders hold and what the checks say.
    var controls: PulseDesignControls {
        PulseDesignControls(isRendering: isRendering,
                            verdict: PulseDesignControls.verdict(for: state.typedName, ownSounds: ownSounds,
                                                                 macOSSounds: macOSSounds),
                            isMaking: isMaking, findings: rendered?.findings ?? [], hasRender: rendered != nil,
                            isReadingAPart: readingPart != nil || isSpeakingWord)
    }

    /// The sounds that may be added as a part: the user's own and macOS's.
    var offeredSounds: (own: [String], macOS: [String]) {
        SoundJoinParts.offeredSounds(own: ownSounds, macOS: macOSSounds)
    }

    /// Whether a part may be added now: there is room, and no sound is being read and no word spoken to be one.
    var canAddPart: Bool { state.parts.canAdd && readingPart == nil && !isSpeakingWord }

    /// Why what is typed cannot be spoken, or nil.
    var wordProblem: String? { PulseDesignText.wordProblem(typedWord) }

    /// Whether the word that is typed may be spoken and added now.
    var canAddWord: Bool {
        guard canAddPart, voices.contains(where: { $0.id == wordVoice }) else { return false }
        if case .success = SoundWord.text(typedWord) { return true }
        return false
    }

    /// Whether a sound may be added as a part now: a part may be, and there is a sound to offer.
    var canAddSound: Bool { canAddPart && !(ownSounds.isEmpty && macOSSounds.isEmpty) }

    /// How long what would be made is, in frames: the pattern's own length while it is the only part, and otherwise
    /// the length the parts were last rendered at, or nil when they did not come to a sound.
    var lengthFrames: Int? {
        state.parts.isPatternAlone ? state.design.frameCount : rendered?.samples.frameCount
    }

    // MARK: - Opening and rendering

    /// Lists the sounds that are taken, off the main actor, and renders the pattern the sheet opened on.
    func open() async {
        let library = library
        let listed = await Task.detached(priority: .userInitiated) {
            Listed(own: library.customSoundNames, macOS: library.systemSoundNames)
        }.value
        guard !isClosed else { return }
        ownSounds = listed.own
        macOSSounds = listed.macOS
        state.refreshSuggestion(ownSounds: listed.own, macOSSounds: listed.macOS)
        requestRender()
    }

    /// The names the two folders hold, read off the main actor.
    private struct Listed: Sendable {
        let own: Set<String>
        let macOS: Set<String>
    }

    /// Renders the pattern off the main actor, under the next number. What comes back is taken only if no newer render
    /// has been asked for since.
    private func requestRender() {
        let design = state.design
        let parts = state.parts
        let sounds = partSounds
        let words = partWords
        let rule = ruleGainDB
        let number = renderTickets.request()
        isRendering = true
        Task { [weak self] in
            let made = await Task.detached(priority: .userInitiated) {
                PulseDesignRendering.render(design, parts: parts, sounds: sounds, words: words, ruleGainDB: rule)
            }.value
            self?.takeRender(made, of: parts, askedFor: number)
        }
    }

    /// What a render came to: a sound, or why the parts are not one, which is said and leaves nothing to play or make.
    private func takeRender(_ made: PulseJoinResult, of parts: SoundJoinParts, askedFor number: Int) {
        guard !isClosed, renderTickets.accept(number) else { return }
        switch made {
        case .success(let sound):
            rendered = sound
            joinProblem = nil
        case .failure(let failure):
            rendered = nil
            joinProblem = PulseDesignText.joinFailure(failure, parts: parts.parts)
        }
        isRendering = renderTickets.isCatchingUp
    }

    // MARK: - Choosing the pattern

    func setPitchHz(_ value: Double) { edit { $0.setPitchHz(value) } }
    func setSecondPitchHz(_ value: Double) { edit { $0.setSecondPitchHz(value) } }
    func setSecondPitchOn(_ on: Bool) { edit { $0.setSecondPitchOn(on) } }
    func setPulseSeconds(_ value: Double) { edit { $0.setPulseSeconds(value) } }
    func setGapSeconds(_ value: Double) { edit { $0.setGapSeconds(value) } }
    func setAskedCount(_ value: Int) { edit { $0.setAskedCount(value) } }
    func choose(_ preset: PulseDesign.Preset) { edit { $0.choose(preset) } }
    func makeMoreUrgent() { edit { $0.makeMoreUrgent() } }

    func setTypedName(_ name: String) {
        state.setTypedName(name)
        message = nil
    }

    /// A change to the choices. A pattern that came to what it was, which is a change that is held to its range or one
    /// that only changed the count asked for, is not rendered again.
    private func edit(_ change: (inout PulseDesignerState) -> Void) {
        let before = state.design
        change(&state)
        guard state.design != before else { return }
        changed()
    }

    /// The pattern has changed: what plays is the pattern as it was and so stops, and the render is asked for.
    private func changed() {
        if isPlaying { stop() }
        message = nil
        requestRender()
    }

    // MARK: - The parts

    /// Adds a sound as the last part, once it has been read (Task 7). A sound that was read before in this sheet is
    /// added at once. One that cannot be read is said so, and the list is as it was.
    func addSound(_ name: String) {
        guard canAddPart else { return }
        guard partSounds[name] == nil else {
            editParts { $0.addSound(name) }
            return
        }
        // What plays is the parts as they were, and Play is off while a sound is read, so the preview stops now and
        // is not left playing with no way to stop it.
        if isPlaying { stop() }
        readingPart = name
        message = nil
        let library = library
        let number = readTickets.request()
        Task { [weak self] in
            let read = await Task.detached(priority: .userInitiated) {
                SoundPartReader(library: library).read(name)
            }.value
            self?.takeRead(read, of: name, askedFor: number)
        }
    }

    private func takeRead(_ read: Result<SampleBuffer, SoundPartFailure>, of name: String, askedFor number: Int) {
        guard !isClosed, readTickets.accept(number) else { return }
        readingPart = nil
        switch read {
        case .success(let samples):
            partSounds[name] = samples
            editParts { $0.addSound(name) }
        case .failure(let failure):
            say(PulseDesignText.partNotAdded(name, failure))
        }
    }

    // MARK: - A spoken word

    func setTypedWord(_ text: String) {
        typedWord = text
        message = nil
    }

    func setWordVoice(_ identifier: String) { wordVoice = identifier }

    /// Has the word that is typed spoken once, silently, by the voice chosen, and adds what was spoken as the last part
    /// (Task 8). The player speaks it; nothing is played and nothing is written. A word that could not be spoken is
    /// said so, without the word, and the list is as it was.
    func addWord() {
        guard canAddWord, case .success(let text) = SoundWord.text(typedWord),
              let voice = voices.first(where: { $0.id == wordVoice }) else { return }
        // As for a sound that is read: Play is off while the word is spoken, so a preview stops now.
        if isPlaying { stop() }
        isSpeakingWord = true
        message = nil
        let player = player
        let number = wordTickets.request()
        Task { [weak self] in
            let spoken = await player.renderWord(text, voiceIdentifier: voice.id)
            self?.takeWord(spoken.flatMap(SoundWord.shaped), text: text, voiceName: voice.name, askedFor: number)
        }
    }

    private func takeWord(_ shaped: Result<SampleBuffer, SoundWord.Failure>, text: String, voiceName: String,
                          askedFor number: Int) {
        guard !isClosed, wordTickets.accept(number) else { return }
        isSpeakingWord = false
        switch shaped {
        case .success(let samples):
            guard state.parts.canAdd else { return }
            partWords[state.parts.upcomingID] = samples
            // Only the word that was spoken is cleared: one typed since is left.
            if SoundWord.text(typedWord) == .success(text) { typedWord = "" }
            editParts { $0.addWord(text, voiceName: voiceName) }
        case .failure(let failure):
            say(PulseDesignText.wordNotAdded(failure))
        }
    }

    func addSilence() { editParts { $0.addSilence() } }
    func addPattern() { editParts { $0.addPattern() } }
    /// Removes a part. What was spoken for a word that is no longer a part is let go.
    func removePart(_ id: Int) {
        editParts { $0.removePart(id) }
        let kept = state.parts.wordKeys
        partWords = partWords.filter { kept.contains($0.key) }
    }
    func movePartUp(_ id: Int) { editParts { $0.movePartUp(id) } }
    func movePartDown(_ id: Int) { editParts { $0.movePartDown(id) } }
    func setSilenceSeconds(_ seconds: Double, for id: Int) { editParts { $0.setSilenceSeconds(seconds, for: id) } }

    /// A change to the parts. A list that came to what it was is not rendered again.
    private func editParts(_ change: (inout PulseDesignerState) -> Void) {
        let before = state.parts
        change(&state)
        guard state.parts != before else { return }
        changed()
    }

    // MARK: - Playing

    func togglePlayback() {
        if isPlaying { stop() } else { play() }
    }

    /// Plays the last render that finished (Ruling 8), at the gain it would be given as an alert, through the player's
    /// test path and never as an alert.
    private func play() {
        guard controls.canPlay, let rendered else { return }
        guard let gain = rendered.previewGainDB else {
            say(PulseDesignText.previewSilent)
            return
        }
        guard let plan = SoundPreviewPlan.make(length: rendered.samples.frameCount, playhead: 0, selection: nil,
                                               loops: false) else { return }
        do {
            let output = try player.testBuffer(rendered.samples, gainDB: gain, from: plan.start, loop: plan.loop)
            message = nil
            outputIsSilent = output.isEffectivelySilent
            isPlaying = true
            startTicker()
        } catch AlertPlayer.Failure.alertPlaying {
            say(PulseDesignText.previewRefused)
        } catch {
            say(PulseDesignText.previewFailed)
        }
    }

    /// Stops the preview.
    func stop() {
        player.stopTest()
        endPreview()
    }

    private func endPreview() {
        isPlaying = false
        ticker?.cancel()
        ticker = nil
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.follow() else { return }
                try? await Task.sleep(for: Self.tick)
            }
        }
    }

    /// Whether the preview goes on: it has ended when the player says it is not playing, which is when it ran out, when
    /// an alert began, or when it was stopped from somewhere else.
    private func follow() -> Bool {
        if player.previewFrame != nil { return true }
        endPreview()
        return false
    }

    // MARK: - Making

    /// Makes the pattern as last rendered into a sound under the name typed, off the main actor, and says whether it
    /// was made. Only what the controls allow now is begun, so that nothing is made under a name that is taken. On
    /// success the alert the sheet was opened from is told the name, and the sheet is to close; on failure it says why
    /// and stays open, with the names that are taken listed again, since a name that was free may not be now.
    func make() async -> Bool {
        guard let name = controls.nameToMake, let samples = rendered?.samples else { return false }
        isMaking = true
        message = nil
        let library = library
        let number = makeTickets.request()
        let made = await Task.detached(priority: .userInitiated) {
            Made(result: SoundMaker(library: library).make(samples: samples, as: name), own: library.customSoundNames,
                 macOS: library.systemSoundNames)
        }.value
        guard !isClosed, makeTickets.accept(number) else { return false }
        isMaking = false
        ownSounds = made.own
        macOSSounds = made.macOS
        // A name that was not typed and has since been taken is suggested again, so the field is not left on a name
        // the sheet now says is in use.
        state.refreshSuggestion(ownSounds: made.own, macOSSounds: made.macOS)
        switch made.result {
        case .success(let given):
            onMade(given)
            return true
        case .failure(let failure):
            say(PulseDesignText.makeFailure(failure))
            return false
        }
    }

    /// What a make came to, with the names the two folders hold once it is done.
    private struct Made: Sendable {
        let result: Result<String, SoundSaveFailure>
        let own: Set<String>
        let macOS: Set<String>
    }

    // MARK: - Saying

    /// Shows a sentence in the sheet, and tells VoiceOver, which does not read what is only drawn.
    private func say(_ sentence: String) {
        message = sentence
        AccessibilityNotification.Announcement(sentence).post()
    }

    // MARK: - Closing

    /// The sheet went away: a preview stops, nothing that is under way is taken, and nothing more is asked for.
    func sheetClosed() {
        isClosed = true
        if isPlaying { player.stopTest() }
        endPreview()
        renderTickets.cancelAll()
        makeTickets.cancelAll()
        readTickets.cancelAll()
        wordTickets.cancelAll()
        isRendering = false
        readingPart = nil
        isSpeakingWord = false
        rendered = nil
        partSounds = [:]
        partWords = [:]
        typedWord = ""
    }
}

extension PulseDesignerModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
