// Sources/NotificationCore/PulseDesignControls.swift
import Foundation

/// What is on and what is off in the sheet that makes a sound (sound editor phase 2 plan, Task 4). A control that
/// would do nothing is off, and never left on to be pressed for no reason.
///
/// **Make is the editor's Save as New, with no sound to replace.** It is on under a name nothing has, and for
/// exactly the findings the editor stops a save for: `SoundFinding.blocksSaving`, the one place that says which
/// they are. It is off while the pattern is being rendered, since the findings are then of the pattern before the
/// last change, and while a make is under way. **Play** is on when there is something to hear, and waits for a render
/// as Make does; a make does not stop it, since what a make writes is not what Play plays.
///
/// The name typed in the sheet is judged by `SoundSaveNaming.verdict`, the function Save as New judges its name
/// by, so that the two cannot disagree about which name is free. The core cannot read the folders, so the names are
/// handed in.
public struct PulseDesignControls: Equatable, Sendable {
    /// A render of the last change is under way, so what the findings say is of the one before it.
    public let isRendering: Bool
    /// What making a sound under the name typed would do.
    public let verdict: SoundSaveNaming.Verdict
    /// A make is under way.
    public let isMaking: Bool
    /// What the checks say of the pattern as last rendered.
    public let findings: [SoundFinding]
    /// There is a sound to play and to make: the last render came to one. It did not when the parts were refused, and
    /// then nothing is played or made, since what would be is not what the sheet shows.
    public let hasRender: Bool
    /// A sound that was added as a part is still being read, so what was rendered is the parts without it.
    public let isReadingAPart: Bool

    public init(isRendering: Bool, verdict: SoundSaveNaming.Verdict, isMaking: Bool, findings: [SoundFinding],
                hasRender: Bool = true, isReadingAPart: Bool = false) {
        self.isRendering = isRendering
        self.verdict = verdict
        self.isMaking = isMaking
        self.findings = findings
        self.hasRender = hasRender
        self.isReadingAPart = isReadingAPart
    }

    /// What making a sound under `typed` would do: the same answer Save as New gives for it.
    public static func verdict(for typed: String, ownSounds: Set<String>, macOSSounds: Set<String>) -> SoundSaveNaming.Verdict {
        SoundSaveNaming.verdict(for: typed, ownSounds: ownSounds, macOSSounds: macOSSounds)
    }

    /// The findings that stop a make, which are those that stop a save.
    public var blockingFindings: [SoundFinding] { findings.filter(\.blocksSaving) }

    // MARK: - Play

    /// Whether the pattern as last rendered would be heard as an alert.
    private var canBeHeard: Bool { !findings.contains { $0.kind == .nothingToHear } }

    public var canPlay: Bool { !isRendering && !isReadingAPart && hasRender && canBeHeard }

    // MARK: - Make

    /// The name a make would be made under, or nil when a make is off: only a name nothing has, since a make never
    /// replaces. The sheet makes the sound under this name and no other.
    public var nameToMake: String? {
        guard canMake, case .free(let name) = verdict else { return nil }
        return name
    }

    public var canMake: Bool {
        guard case .free = verdict else { return false }
        return !isRendering && !isReadingAPart && hasRender && !isMaking && blockingFindings.isEmpty
    }

    /// The sentence beside the name field that says what is wrong with the name, or nil for one that is free. A name
    /// of a sound of the user's own is not offered to be saved over: a make never replaces.
    public var nameNote: String? {
        switch verdict {
        case .free: return nil
        case .refused(let problem): return SoundEditorText.nameProblem(problem)
        case .yours(let name): return SoundEditorText.nameInUse(name, replaceable: false)
        }
    }
}
