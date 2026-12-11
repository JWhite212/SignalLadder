// Sources/SignalLadder/RuleEditorModel.swift
import AppKit
import AVFoundation
import Foundation
import Combine
import NotificationCore
import AlertAudio
import RuleStorage
import ShortcutRunner

/// The rule editor's state: the draft, the file it was made from, and the
/// notifications held in memory to try it on.
///
/// Thin by design. What the file means, what a rule's problems are, what the
/// dry-run says and how a condition is edited are all tested functions in
/// `NotificationCore`; how the file is written is `RulesFile`. This holds the
/// draft and calls them.
///
/// An unsaved draft never governs a real alert: nothing here reaches the
/// pipeline until a save succeeds, and then `onSaved` applies it at once.
@MainActor
final class RuleEditorModel: ObservableObject {
    /// The draft: every rule, in priority order.
    @Published var rules: [Rule] = []
    @Published var selection: Rule.ID?
    /// Why the file cannot be edited here, or nil when it can.
    @Published private(set) var readOnly: RulesDocument.ReadOnlyReason?
    /// The notifications held in memory, newest first — the dry-run's ground.
    @Published private(set) var captures: [InspectorEntry] = []
    /// The notification the editor was last opened from, offered for
    /// "Add Condition from This Notification".
    @Published private(set) var source: CapturedNotification?

    /// Puts the rules in rules.json into effect — after a save, or when the
    /// file was edited by hand and not yet reloaded.
    var onApply: (() -> Void)?
    /// Told when Add Sound has added a sound, and whether it replaced one: a rule
    /// in effect may name it, and may have been warned about for want of it.
    var onSoundAdded: ((_ replaced: Bool) -> Void)?
    /// Opens a sound in the sound editor, which the app holds the window of: the name the alert has, the alert's own
    /// gain, and what to do with the name a Save as New gave the sound.
    var onEditSound: ((_ name: String, _ ruleGainDB: Double, _ saved: @escaping (String) -> Void) -> Void)?
    /// While a chosen sound is being read and checked, so that a second is not begun.
    @Published private(set) var isAddingSound = false

    /// Told the Shortcut's name when a test of it from the editor has started
    /// it, so a held failure of that Shortcut can go.
    var onShortcutStarted: ((String) -> Void)?

    /// Told the Shortcut's name when a test of it said "Started" and then
    /// stopped with an error, so the failure its start cleared can come back.
    var onShortcutTestFailedLate: ((String) -> Void)?

    /// How the last Shortcut test ended, with the name it was for. Held here
    /// and not in a view, so switching rules while a test runs is safe, and
    /// shown only beside a field that still holds that name.
    @Published private(set) var shortcutTest: ShortcutTest.Report?
    /// Whether a test is running, so a second press cannot page twice.
    @Published private(set) var isTestingShortcut = false

    /// The rules the file holds and the version it declares, which only
    /// `show(_:)` sets, and in one assignment, so the two cannot part: a
    /// version kept from another file would report an old gate problem
    /// against a file that now satisfies it, or none against one that does not.
    private struct LoadedDocument {
        var rules: [Rule] = []
        /// nil for no file, and for one that could not be shown.
        var fileVersion: Int?
    }

    private var loadedDocument = LoadedDocument()
    var loadedRules: [Rule] { loadedDocument.rules }
    private var loaded = RulesFile.Snapshot(data: nil)
    private let store: RuleStore
    private var sounds = RuleSetCodec.SoundCheck.none
    /// Whether each sound can play, remembered for the session so typing does
    /// not re-read the sound folders on every keystroke. Cleared on reload.
    private var playability: [String: String?] = [:]

    init(store: RuleStore) {
        self.store = store
    }

    /// Whether the draft differs from the file. What Revert follows.
    var hasUnsavedChanges: Bool { readOnly == nil && rules != loadedRules }

    /// Whether Save is offered: an edit, or a file that declares too little
    /// for a rule it holds, which no edit would otherwise let the user fix
    /// (M5 ruling 2). Decided in `RulesDocument`, where it is tested.
    var canSave: Bool {
        readOnly == nil
            && RulesDocument.canSave(draft: rules, loaded: loadedRules, fileVersion: loadedDocument.fileVersion)
    }

    /// Whether what the editor shows is what the app is running.
    var saveState: EditorText.SaveState {
        EditorText.saveState(draft: rules, saved: loadedRules,
                                    fileIsInEffect: loaded.fingerprint == store.appliedFingerprint,
                                    fileVersion: loadedDocument.fileVersion,
                                    broken: { [unowned self] in !self.problems(in: $0).isEmpty })
    }

    func putIntoEffect() {
        onApply?()
    }
    var isEditable: Bool { readOnly == nil }
    var selectedIndex: Int? { rules.firstIndex { $0.id == selection } }

    // MARK: - Loading

    /// Reads the file afresh and discards the draft.
    func reloadFromDisk() {
        refreshSounds()
        do {
            loaded = try store.file.read()
        } catch {
            show(.readOnly(.unreadable(String(describing: error))))
            return
        }
        show(RulesDocument.load(loaded.data))
    }

    func refreshCaptures(from buffer: CaptureRingBuffer) {
        captures = buffer.entries
    }

    private func show(_ document: RulesDocument) {
        switch document {
        case .editable(let rules, let fileVersion):
            readOnly = nil
            self.rules = rules
            loadedDocument = LoadedDocument(rules: rules, fileVersion: fileVersion)
        case .readOnly(let reason):
            readOnly = reason
            rules = []
            loadedDocument = LoadedDocument()
        }
        if selectedIndex == nil { selection = rules.first?.id }
    }

    private func refreshSounds() {
        let base = store.soundCheck
        playability = [:]
        sounds = RuleSetCodec.SoundCheck(available: base.available, unplayable: { [weak self] name in
            let key = name.lowercased()
            if let known = self?.playability[key] { return known }
            let result = base.unplayable?(name)
            self?.playability[key] = result
            return result
        }, voices: base.voices, shortcuts: base.shortcuts)
    }

    // MARK: - Saving

    enum SaveResult {
        case saved
        /// The file changed since it was read; nothing was written.
        case conflict(RulesChange)
        case failed(String)
    }

    func save() -> SaveResult {
        do {
            switch try store.file.save(try RuleSetCodec.encode(rules), expecting: loaded.fingerprint) {
            case .saved:
                didSave()
                return .saved
            case .changedOnDisk(let current):
                return .conflict(RulesChange.between(loaded.data, current.data))
            }
        } catch {
            return .failed(EditorText.saveFailureReason(error))
        }
    }

    /// The answer to a conflict: overwrite what is on disk now. It is kept
    /// under its own dated name.
    func saveReplacingDisk() -> SaveResult {
        do {
            try store.file.saveReplacing(try RuleSetCodec.encode(rules), at: Date())
            didSave()
            return .saved
        } catch {
            return .failed(EditorText.saveFailureReason(error))
        }
    }

    private func didSave() {
        // Read back what was written, so the draft, the fingerprint and the
        // ids the save wrote into the file all agree.
        reloadFromDisk()
        onApply?()
    }

    func revert() {
        rules = loadedRules
        if selectedIndex == nil { selection = rules.first?.id }
    }

    // MARK: - The list

    func addRule() {
        let rule = Rule(name: EditorText.newRuleName, condition: .blank, isEnabled: false)
        rules.insert(rule, at: (selectedIndex.map { $0 + 1 }) ?? rules.count)
        selection = rule.id
    }

    /// A copy starts switched off: it is new, and unproven.
    func duplicate(_ id: Rule.ID) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        var copy = rules[index]
        copy.id = UUID()
        copy.name += EditorText.copySuffix
        copy.isEnabled = false
        rules.insert(copy, at: index + 1)
        selection = copy.id
    }

    func delete(_ id: Rule.ID) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        rules.remove(at: index)
        if selection == id { selection = rules.indices.contains(index) ? rules[index].id : rules.last?.id }
    }

    /// A drag in the list. The new order goes into the draft itself, so it
    /// is an unsaved edit until Save writes it.
    func move(from source: IndexSet, to destination: Int) {
        rules = RuleOrder.moving(rules, fromOffsets: source, toOffset: destination)
    }

    /// Whether a rule can go one place up or down, so the row offers only
    /// the steps that move it.
    func canStep(_ id: Rule.ID, _ direction: RuleOrder.Direction) -> Bool {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return false }
        return RuleOrder.destination(of: index, direction, count: rules.count) != nil
    }

    /// Moves a rule one place, for Move Up and Move Down, which the keyboard
    /// and VoiceOver can reach where a drag cannot. The same move as a drop.
    func step(_ id: Rule.ID, _ direction: RuleOrder.Direction) {
        guard let index = rules.firstIndex(where: { $0.id == id }),
              let destination = RuleOrder.destination(of: index, direction, count: rules.count) else { return }
        move(from: [index], to: destination)
    }

    /// Moves a rule to `index`, for "Move above".
    func move(_ id: Rule.ID, to index: Int) {
        guard let from = rules.firstIndex(where: { $0.id == id }), rules.indices.contains(index) else { return }
        rules.insert(rules.remove(at: from), at: index)
    }

    /// A new rule from a real notification (§7.3), placed so it is not born
    /// shadowed. Only into an editable document: a read-only one says why.
    func makeRule(from entry: InspectorEntry) {
        source = entry.captured
        guard isEditable else { return }
        // Made again from the same app's banner, an untouched one is selected and not doubled.
        if let made = RuleSeed.untouchedSeed(for: entry.captured, in: rules) { return selection = made }
        let rule = RuleSeed.rule(from: entry.captured)
        rules.insert(rule, at: RuleSeed.insertionIndex(for: entry.captured, facts: entry.context.facts, in: rules))
        selection = rule.id
    }

    // MARK: - What the tested core says

    /// A rule exactly as the file holds it is judged by the file's version,
    /// as the loader judges it; one the draft has changed or added is not,
    /// since a save writes it at the version it needs.
    func problems(in rule: Rule) -> [String] {
        let version = RulesDocument.keptVersion(for: rule, loaded: loadedRules, fileVersion: loadedDocument.fileVersion)
        return RulesDocument.problems(in: rule, fileVersion: version)
    }

    /// What the loader warns about a rule's Shortcut, which stays in effect, as
    /// advice beside the field it is about, and never as a problem (M5 ruling 21).
    func warnings(in rule: Rule) -> [String] {
        RuleWarnings.sentences(for: rule, sounds: sounds)
    }

    /// What the loader warns about a rule's sounds and voices, which stays in
    /// effect and plays the fallback sound when it would make none, as advice
    /// beneath the rule's name, and never as a problem.
    func alertWarnings(in rule: Rule) -> [String] {
        RuleWarnings.alertSentences(for: rule, sounds: sounds)
    }

    func dryRun(for id: Rule.ID) -> DryRun? {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return nil }
        return DryRun.report(forRuleAt: index, in: rules, over: captures)
    }

    /// Whether this rule's dry-run describes something not yet saved,
    /// including a move made with the dry-run's own Move Above, and a rule the
    /// loader is refusing for the version its file declares, which a save fixes.
    func isUnsaved(_ id: Rule.ID) -> Bool {
        DryRun.isUnsaved(id, draft: rules, saved: loadedRules, fileVersion: loadedDocument.fileVersion)
    }

    /// Lets go of the notification the editor was opened from. Called when
    /// the window closes, so its text is held no longer than it is useful.
    func forgetSource() {
        source = nil
    }

    var availableSounds: [String] {
        (sounds.available ?? []).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    // MARK: - Trying a sound

    /// Plays the rule's sound at the rule's gain. Returns why it could not,
    /// or nil when it played.
    func testSound(_ name: String, gainDB: Double) -> String? {
        do {
            try store.player.testSound(name, ruleGainDB: gainDB)
            return nil
        } catch {
            return String(describing: error)
        }
    }

    // MARK: - Adding a sound

    /// Copies a sound the user chose into their sounds folder and lists the
    /// sounds again, so the new one can be chosen at once.
    ///
    /// The reading, copying and decoding are done off the main actor, which
    /// is where notifications are read and alerts set off: a large file, or
    /// one that has to arrive from the cloud first, must not hold a page up.
    /// Only the giving of its name, a few renames, is done here. Then
    /// `onSoundAdded` has the rules' warnings worked out again, which lifts
    /// one about a sound that was missing and is now there, and when a sound
    /// was replaced has the player forget what it had decoded first, so that
    /// the next alert plays the new sound and does not stop to read it.
    func addSound(from file: URL, replacing: Bool = false) async -> Result<String, SoundImport.Refusal> {
        isAddingSound = true
        defer { isAddingSound = false }
        let library = store.sounds
        let staged = await Task.detached(priority: .userInitiated) {
            SoundImport(library: library).stage(file, replacing: replacing)
        }.value
        let result: Result<String, SoundImport.Refusal>
        switch staged {
        case .failure(let refusal): result = .failure(refusal)
        case .success(let staging): result = SoundImport(library: library).install(staging, replacing: replacing)
        }
        if case .success = result {
            onSoundAdded?(replacing)
            objectWillChange.send()
            refreshSounds()
        }
        return result
    }

    // MARK: - The sound editor

    /// Edit Sound…: hands the sound to the sound editor.
    func editSound(_ name: String, gainDB: Double, saved: @escaping (String) -> Void) {
        onEditSound?(name, gainDB, saved)
    }

    /// How many rules play a sound: the rules in effect and the draft, each once. The sound editor asks it before a
    /// save replaces a sound, to say how many will play the new one.
    func rulesNaming(_ sound: String) -> Int {
        SoundUse.count(naming: sound, inSaved: loadedRules, andDraft: rules)
    }

    /// The sound editor has saved a sound: the sounds are listed again, so that a new one can be chosen at once, and
    /// when the save took the place of a sound the player lets go of what it had decoded (`onSoundAdded` is told it
    /// replaced one). A Save as New is under a name nothing had, so what the player holds is still right and is not
    /// let go. Whether it replaced is worked out first: listing the sounds again puts the new name among them.
    func soundSaved(_ name: String) {
        let replaced = AlertEditing.savedSoundReplaces(name, among: availableSounds)
        onSoundAdded?(replaced)
        objectWillChange.send()
        refreshSounds()
    }

    // MARK: - Making a sound

    /// The sheet that makes a sound, for the alert of the rule that is selected at the step `role`, which a make then
    /// names (`soundMade`). Nil when no rule is selected. The sheet is held by the view that opens it.
    func makeSoundDesigner(for role: AlertEditing.Role, ruleGainDB: Double) -> PulseDesignerModel? {
        guard let id = selection else { return nil }
        // A word is spoken with a voice of the editor's own list, starting on the voice this step's alert speaks with.
        let voices = availableVoices
        let own = rules.first { $0.id == id }.flatMap { AlertEditing.speechVoice(for: role, in: $0) }
        let starting = voices.contains { $0.id == own } ? own ?? defaultVoice : defaultVoice
        return PulseDesignerModel(role: role, ruleGainDB: ruleGainDB, library: store.sounds, player: store.player,
                                  voices: voices, startingVoice: starting,
                                  onMade: { [weak self] name in self?.soundMade(name, for: role, inRule: id) })
    }

    /// A sound has been made: the sounds are listed again and `onSoundAdded` is told, as it is for an added sound
    /// that took no sound's place, so that the rules' warnings are worked out again and nothing the player holds is let
    /// go. Then the alert of `role` in the rule the sheet was opened from names it as a change to the draft, which
    /// `AlertEditing.naming(made:for:in:)` makes to that alert and to no other. A rule that has gone since is left.
    func soundMade(_ name: String, for role: AlertEditing.Role, inRule id: Rule.ID) {
        onSoundAdded?(false)
        objectWillChange.send()
        refreshSounds()
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[index] = AlertEditing.naming(made: name, for: role, in: rules[index])
    }

    /// Opens the user's sounds folder in the Finder, made first if it is not
    /// there. Returns why it could not, or nil when it opened.
    func showSoundsFolder() -> String? {
        do {
            NSWorkspace.shared.open(try SoundImport(library: store.sounds).makeFolder())
            return nil
        } catch {
            return EditorText.soundsFolderNotOpened(error.localizedDescription)
        }
    }

    var outputIsSilent: Bool { OutputState.current().isEffectivelySilent }

    /// The sound a new sound alert starts with.
    var defaultSound: String {
        availableSounds.first { $0.caseInsensitiveCompare("Glass") == .orderedSame } ?? availableSounds.first ?? "Glass"
    }

    // MARK: - Trying a Shortcut

    /// Runs the Shortcut named `name` with a plainly marked test notification
    /// of its own, which really runs it, and publishes how it ended with the
    /// name it was for. A start also tells `onShortcutStarted`, since a launch
    /// of that Shortcut is what clears a held failure of it. Does nothing when
    /// the button would not have been offered. It never touches the audio
    /// graph, so it is not refused while an alert plays.
    func testShortcut(name: String) {
        guard ShortcutTest.canRun(name: name, pending: isTestingShortcut) else { return }
        isTestingShortcut = true
        store.shortcuts.run(name: name, fields: ShortcutRunner.Fields(AlertEditing.shortcutTestNotification),
                            completion: { [weak self] outcome in
            guard let self else { return }
            // Listed again after any result, since the list is remembered per
            // check: a Shortcut made while the editor was open would read
            // "not found" until Reload Rules, and with no menu of Shortcuts
            // this is how a fixed name stops being reported.
            refreshSounds()
            switch outcome {
            case .launched:
                shortcutTest = ShortcutTest.Report(name: name, outcome: .started)
                onShortcutStarted?(name)
            case .failed(let reason):
                shortcutTest = ShortcutTest.Report(name: name, outcome: .failed(reason))
            }
            isTestingShortcut = false
        }, lateFailure: { [weak self] reason in
            // It said "Started" and then stopped with an error (1.1 plan, Ruling
            // 16). The failure its start cleared comes back, whatever the report
            // now shows. Its own is shown beside the button if the report is
            // still this Shortcut's, and held nowhere, as a failed test's is not.
            self?.onShortcutTestFailedLate?(name)
            guard let self, shortcutTest?.name == name else { return }
            shortcutTest = ShortcutTest.Report(name: name, outcome: .failed(reason))
        })
    }

    // MARK: - Voices

    /// An installed voice, as the picker lists it. Enhanced voices say so in
    /// their own name.
    struct Voice: Hashable, Identifiable {
        let id: String
        let name: String
        let language: String
    }

    /// Every installed voice (§5.9). `speechVoices()` never returns a Siri
    /// voice, so none is offered. Not filtered by language: a notification's
    /// text is in whatever language its app wrote it. The Mac's own language
    /// comes first.
    var availableVoices: [Voice] {
        let own = AVSpeechSynthesisVoice.currentLanguageCode()
        return AVSpeechSynthesisVoice.speechVoices()
            .map { Voice(id: $0.identifier, name: $0.name, language: $0.language) }
            .sorted {
                if ($0.language == own) != ($1.language == own) { return $0.language == own }
                if $0.language != $1.language { return $0.language < $1.language }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
    }

    /// The voice new speech starts with: the Mac's own default, else the first
    /// installed. Never empty while any voice is installed, since an empty
    /// voice is a problem at load.
    var defaultVoice: String {
        let installed = availableVoices
        if let own = AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())?.identifier,
           installed.contains(where: { $0.id == own }) {
            return own
        }
        return installed.first?.id ?? ""
    }

    /// Warms and measures a voice when it is chosen, so Test Speech usually
    /// finds it ready.
    func prepareVoice(_ identifier: String) {
        Task { [player = store.player] in try? await player.prepareSpeech(voiceIdentifier: identifier) }
    }

    /// Says the rule's template, filled from a made-up notification, at the
    /// rule's voice, rate, pitch and gain. Returns why it could not, or nil.
    func testSpeech(_ speech: SpeechAction) -> String? {
        do {
            try store.player.testSpeech(speech.rendered(for: AlertEditing.sampleNotification),
                                        voiceIdentifier: speech.voiceIdentifier, rate: speech.rate,
                                        pitchMultiplier: speech.pitchMultiplier, ruleGainDB: speech.gainDB)
            return nil
        } catch {
            return String(describing: error)
        }
    }
}
