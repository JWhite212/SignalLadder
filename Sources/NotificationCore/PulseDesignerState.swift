// Sources/NotificationCore/PulseDesignerState.swift
import Foundation

/// What the sheet that makes a sound holds and decides, apart from the work it hands to other threads (sound editor
/// phase 2 plan, Rulings 5, 7 and 10 and Task 5): the pattern, the number of pulses that was asked for, the name typed
/// and whether the person has typed it. It is a value, so that every decision in it is a test and the model that holds
/// it only reads, hands on and shows.
///
/// **The pattern opens on a step of the ladder.** The first alert opens on the preset the sheet starts from, the repeat
/// on that pattern made more urgent once and the last step on it made more urgent twice, so that the later steps of a
/// rule start from a pattern that is heard as more insistent (Ruling 5). A preset chosen in the sheet is stepped the
/// same way for the step it is opened from.
///
/// **The count asked for is kept.** A `PulseDesign` lowers its count for good when a pulse or a gap is made longer, so
/// that the pattern stays within 30 seconds (Ruling 7). Were the design the only record, a pulse made shorter again
/// would not give the pulses back. So the count the person asked for is kept here, and the design is made again from it
/// on every change; the sheet says the count the pattern came to when that is fewer.
///
/// **The name follows the suggestion until it is typed.** A name that no one has typed is the one suggested for the
/// step and is made again when the sounds that are taken are known; once the field has been typed in, the name is the
/// person's.
public struct PulseDesignerState: Equatable, Sendable {
    /// How far each control moves with a step. The sliders and steppers hold to these, so that a pitch is not
    /// offered to the hertz and a length is offered to the hundredth of a second, and the sheet types none of them.
    public enum Steps {
        public static let pitchHz = 5.0
        public static let seconds = 0.01
    }

    /// The pattern a rule's first alert opens on, and the one the others are stepped from.
    public static let openingPreset = PulseDesign.steadyBeeps

    /// The pitch a second pitch starts at when it is switched on, as a multiple of the first: a fifth above.
    public static let secondPitchRatio = 1.5

    /// The alert of a rule the sheet was opened from, which decides what it opens on and what the name says.
    public let role: AlertEditing.Role
    /// The pattern as it is: the asked-for count held to what fits in 30 seconds.
    public private(set) var design: PulseDesign
    /// The number of pulses the person asked for, held to the range of a count and not to what fits.
    public private(set) var askedCount: Int
    /// What is in the name field.
    public private(set) var typedName: String
    /// Whether the person has typed in the name field, after which it is no longer made again from the suggestion.
    public private(set) var nameIsEdited = false
    /// The parts the sound is made of, in order (Task 7): the pattern alone until a part is added.
    public private(set) var parts = SoundJoinParts()
    /// The sounds that are taken, as they were last handed in, which a name suggested after the parts change is made
    /// among.
    private var ownSounds: Set<String>
    private var macOSSounds: Set<String>

    /// A sheet opened for `role`, with the name suggested for it among the sounds that are taken. Until the sounds that
    /// are taken are known they are handed in empty and `refreshSuggestion` is called when they are.
    public init(role: AlertEditing.Role, ownSounds: Set<String> = [], macOSSounds: Set<String> = []) {
        self.role = role
        design = Self.pattern(startingFrom: Self.openingPreset, for: role)
        askedCount = design.count
        self.ownSounds = ownSounds
        self.macOSSounds = macOSSounds
        typedName = Self.suggestedName(for: role, ownSounds: ownSounds, macOSSounds: macOSSounds)
    }

    // MARK: - What a step opens on

    /// How many times a step of the ladder has its pattern made more urgent: none for the first alert, once for the
    /// repeat and twice for the last step.
    public static func urgencySteps(for role: AlertEditing.Role) -> Int {
        switch role {
        case .first: return 0
        case .repeating: return 1
        case .final: return 2
        }
    }

    /// `base` made more urgent as many times as `role` has steps.
    public static func pattern(startingFrom base: PulseDesign, for role: AlertEditing.Role) -> PulseDesign {
        (0..<urgencySteps(for: role)).reduce(base) { design, _ in design.moreUrgent() }
    }

    // MARK: - The pattern

    /// Whether the pattern has fewer pulses than were asked for.
    public var countWasLowered: Bool { design.count < askedCount }

    /// The count the pattern came to, when it is fewer than was asked for: what the sheet says.
    public var loweredCount: Int? { countWasLowered ? design.count : nil }

    /// Whether every other pulse has a pitch of its own.
    public var hasSecondPitch: Bool { design.secondPitchHz != nil }

    public mutating func setPitchHz(_ value: Double) {
        remake(pitchHz: value)
    }

    /// The second pitch, or nil for one pitch throughout.
    public mutating func setSecondPitchHz(_ value: Double?) {
        remake(secondPitchHz: .some(value))
    }

    /// Switches the second pitch on, a fifth above the first, or off.
    public mutating func setSecondPitchOn(_ on: Bool) {
        guard on != hasSecondPitch else { return }
        remake(secondPitchHz: .some(on ? design.pitchHz * Self.secondPitchRatio : nil))
    }

    public mutating func setPulseSeconds(_ value: Double) {
        remake(pulseSeconds: value)
    }

    public mutating func setGapSeconds(_ value: Double) {
        remake(gapSeconds: value)
    }

    /// The number of pulses asked for, held to the range of a count. The pattern may come to fewer.
    public mutating func setAskedCount(_ value: Int) {
        askedCount = Self.clampedCount(value)
        remake()
    }

    /// Starts again from a preset, stepped for the step of the ladder the sheet was opened from. The name is left
    /// as it is.
    public mutating func choose(_ preset: PulseDesign.Preset) {
        design = Self.pattern(startingFrom: preset.design, for: role)
        askedCount = design.count
    }

    /// One step more urgent: a shorter gap, higher pitches and more pulses, by `PulseDesign.moreUrgent()`, applied to
    /// the pattern with the count that was asked for and not the one it came to.
    public mutating func makeMoreUrgent() {
        let stepped = Self.pattern(of: design, count: askedCount).moreUrgent()
        askedCount = Self.clampedCount(askedCount + PulseDesign.UrgencyStep.extraPulses)
        design = stepped
    }

    /// The pattern again from what it holds and `count` pulses, so that nothing is carried from an earlier lowering.
    private static func pattern(of design: PulseDesign, count: Int) -> PulseDesign {
        PulseDesign(pitchHz: design.pitchHz, secondPitchHz: design.secondPitchHz, pulseSeconds: design.pulseSeconds,
                    gapSeconds: design.gapSeconds, count: count)
    }

    /// Every change is made here: the choices as they were with the one that changed, and the count that was asked for.
    private mutating func remake(pitchHz: Double? = nil, secondPitchHz: Double?? = nil, pulseSeconds: Double? = nil,
                                 gapSeconds: Double? = nil) {
        design = PulseDesign(pitchHz: pitchHz ?? design.pitchHz,
                             secondPitchHz: secondPitchHz ?? design.secondPitchHz,
                             pulseSeconds: pulseSeconds ?? design.pulseSeconds,
                             gapSeconds: gapSeconds ?? design.gapSeconds,
                             count: askedCount)
    }

    private static func clampedCount(_ value: Int) -> Int {
        min(max(value, PulseDesign.Limits.count.lowerBound), PulseDesign.Limits.count.upperBound)
    }

    // MARK: - The name

    /// The name suggested for the step among the sounds that are taken: the sheet's base name, with the step's word.
    public static func suggestedName(for role: AlertEditing.Role, ownSounds: Set<String>, macOSSounds: Set<String>,
                                     joined: Bool = false) -> String {
        SoundSaveNaming.suggestedName(forMadeSound: joined ? PulseDesignText.joinedBaseName : PulseDesignText.baseName,
                                      role: role, ownSounds: ownSounds, macOSSounds: macOSSounds)
    }

    /// The name has been typed in. From now on it is the person's.
    public mutating func setTypedName(_ name: String) {
        typedName = name
        nameIsEdited = true
    }

    /// The sounds that are taken have been listed again: a name that has not been typed is the suggestion for them. A
    /// name that has been typed is not touched.
    public mutating func refreshSuggestion(ownSounds: Set<String>, macOSSounds: Set<String>) {
        self.ownSounds = ownSounds
        self.macOSSounds = macOSSounds
        suggestAgain()
    }

    /// The name suggested for what the parts are now, unless one has been typed: the pattern alone is a pulse, and
    /// anything else is a joined sound and is called one.
    private mutating func suggestAgain() {
        guard !nameIsEdited else { return }
        typedName = Self.suggestedName(for: role, ownSounds: ownSounds, macOSSounds: macOSSounds,
                                       joined: !parts.isPatternAlone)
    }

    // MARK: - The parts

    /// Every change to the parts is made here, so that a name that was not typed follows what the parts are.
    private mutating func changeParts<Value>(_ change: (inout SoundJoinParts) -> Value) -> Value {
        let value = change(&parts)
        suggestAgain()
        return value
    }

    /// Adds a sound as the last part, and returns the part's number, or nil when no more may be added.
    @discardableResult
    public mutating func addSound(_ name: String) -> Int? { changeParts { $0.addSound(name) } }

    /// Adds a word that was spoken as the last part (Task 8), kept under the number it returns.
    @discardableResult
    public mutating func addWord(_ text: String, voiceName: String) -> Int? {
        changeParts { $0.addWord(text, voiceName: voiceName) }
    }

    @discardableResult
    public mutating func addSilence() -> Int? { changeParts { $0.addSilence() } }

    @discardableResult
    public mutating func addPattern() -> Int? { changeParts { $0.addPattern() } }

    public mutating func removePart(_ id: Int) { changeParts { $0.remove(id) } }

    public mutating func movePartUp(_ id: Int) { changeParts { $0.moveUp(id) } }

    public mutating func movePartDown(_ id: Int) { changeParts { $0.moveDown(id) } }

    public mutating func setSilenceSeconds(_ seconds: Double, for id: Int) {
        changeParts { $0.setSilenceSeconds(seconds, for: id) }
    }
}
