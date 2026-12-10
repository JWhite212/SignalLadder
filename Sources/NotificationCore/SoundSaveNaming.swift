// Sources/NotificationCore/SoundSaveNaming.swift
import Foundation

/// The name an edited sound is saved under (sound editor plan, Ruling 9).
///
/// The suggestion is the source's name with the next number that is free, so the
/// sound a rule names is never taken from it without asking. It is never a name
/// macOS has, which a file of the user's would take the place of for every rule
/// that names it, and never a name the user already has: saving over one of the
/// user's own sounds is a different answer, asked for by typing its name, and
/// the window asks before it does it.
///
/// The core cannot read the folders, so the names that are taken are handed in.
/// Names are compared ignoring case, as `SoundLibrary` compares them.
public enum SoundSaveNaming {
    /// The longest name a sound may have. The same limit `SoundInstall` holds a
    /// name to, which a test in `AlertAudioTests` keeps equal.
    public static let longestName = 100
    /// The longest a name may be in bytes, which is not the same limit: a file's name is held to
    /// bytes, and a letter can take up to four. It is what is left of the 255 a file's name may have
    /// when a sound that is being replaced is set aside under a name that holds its own and more
    /// (`SoundInstall.asideName`), so that every name the window passes can be saved over, and a test
    /// in `AlertAudioTests` keeps it equal to that.
    public static let longestNameBytes = 197

    /// How many bytes a name takes as a file's name in the folder. The folder stores a name decomposed: a
    /// letter with an accent is the letter and the accent, which is 3 bytes for é and not 2, and a Korean
    /// syllable is its parts, 9 bytes and not 3. A name is held to the limit as it is stored, and not as
    /// it was typed.
    public static func fileNameBytes(of name: String) -> Int {
        name.decomposedStringWithCanonicalMapping.utf8.count
    }

    /// What is wrong with a name that was typed.
    public enum Problem: Equatable, Sendable {
        case blank
        /// More than `longestName` characters.
        case tooLong
        /// Within the limit in characters, and still too many bytes to be a file's name.
        case tooLongAsAFileName
        /// A name that begins with a dot is hidden, and the library would not list it.
        case startsWithDot
        /// A slash, a colon, a backslash, or a line break or other control character.
        case unsafeCharacter
        /// macOS has a sound of this name, spelt as given here.
        case macOSSound(String)
    }

    /// What saving under a typed name would do.
    public enum Verdict: Equatable, Sendable {
        /// Nothing has the name: a new sound, under the name with its spaces taken off.
        case free(String)
        /// One of the user's own sounds has it, spelt as given here: saving would
        /// replace it, and the window asks first.
        case yours(String)
        case refused(Problem)
    }

    /// The name offered for the sound edited from `source`: its name with the next
    /// number that no sound of the user's and no macOS sound has. "Alarm" is
    /// offered as "Alarm 2", and "Alarm 2" as "Alarm 3", so that saving again and
    /// again counts up and does not pile numbers on. A number is a counter only when
    /// it is one to three digits after a space, so "Alarm 2024" becomes "Alarm 2024 2".
    public static func suggestedName(for source: String, ownSounds: Set<String>, macOSSounds: Set<String>) -> String {
        let taken = ownSounds.union(macOSSounds)
        let name = source.trimmingCharacters(in: .whitespacesAndNewlines)
        var base = name
        var number = 2
        if let space = name.lastIndex(of: " ") {
            let digits = name[name.index(after: space)...]
            let rest = name[..<space].trimmingCharacters(in: .whitespaces)
            if (1...3).contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isNumber }),
               !rest.isEmpty, let counted = Int(digits) {
                base = rest
                number = max(counted + 1, 2)
            }
        }
        if base.isEmpty { base = SoundEditorText.untitledSoundName }
        while true {
            let candidate = fitted(base, tail: " \(number)")
            if spelling(of: candidate, in: taken) == nil { return candidate }
            number += 1
        }
    }

    /// The name offered for a sound that is made and not edited, which has no source to take its name from: the base
    /// name for a rule's first alert, "<base> repeat" for its repeat and "<base> final" for its last step (the words
    /// are `PulseDesignText.tierWord`), so that a sound made for a later step says which step it is for. When that is
    /// taken it is given the next number that is free: "Pulse repeat 2". It is never a macOS sound's name and never one
    /// the user has, in any letter case, and it is cut to the same limits a name is held to, in characters and in
    /// the bytes the folder stores, by the same cut the suggestion for an edited sound is, whole letters at a time.
    /// The base is what is cut, so that the word and the number it ends with are kept.
    ///
    /// A name that is blank is "Sound". A base with a character no name may have is not cleaned: the verdict says so.
    public static func suggestedName(forMadeSound base: String, role: AlertEditing.Role, ownSounds: Set<String>,
                                     macOSSounds: Set<String>) -> String {
        let taken = ownSounds.union(macOSSounds)
        let name = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let word = PulseDesignText.tierWord(for: role).map { " " + $0 } ?? ""
        var number = 1
        while true {
            let candidate = fitted(name, tail: word + (number == 1 ? "" : " \(number)"))
            if spelling(of: candidate, in: taken) == nil { return candidate }
            number += 1
        }
    }

    /// `base` with `tail` after it, as a name that holds to the limits: the base is cut so that the tail fits, in
    /// characters and in bytes, whole letters at a time, and not at a space, which would leave two. A letter that is
    /// itself too many bytes is cut away with the rest, and the name that is left is the plain one.
    private static func fitted(_ base: String, tail: String) -> String {
        var head = String(base.prefix(longestName - tail.count))
        while !head.isEmpty, fileNameBytes(of: head + tail) > longestNameBytes { head.removeLast() }
        head = head.trimmingCharacters(in: .whitespaces)
        if head.isEmpty { head = SoundEditorText.untitledSoundName }
        return head + tail
    }

    /// What saving under `typed` would do. A macOS name is refused even when the
    /// user has a sound of that name, because the install refuses it.
    public static func verdict(for typed: String, ownSounds: Set<String>, macOSSounds: Set<String>) -> Verdict {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .refused(.blank) }
        guard name.count <= longestName else { return .refused(.tooLong) }
        guard fileNameBytes(of: name) <= longestNameBytes else { return .refused(.tooLongAsAFileName) }
        guard !name.hasPrefix(".") else { return .refused(.startsWithDot) }
        let unsafe = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        guard name.unicodeScalars.allSatisfy({ !unsafe.contains($0) }) else { return .refused(.unsafeCharacter) }
        if let system = spelling(of: name, in: macOSSounds) { return .refused(.macOSSound(system)) }
        if let own = spelling(of: name, in: ownSounds) { return .yours(own) }
        return .free(name)
    }

    /// Whether `name` is a sound that can be saved over: one of the user's own that
    /// macOS does not also have a sound of the name of, and whose name is short enough, in
    /// bytes as the folder stores it, for the sound to be set aside while it is replaced. A sound
    /// that was added under a longer name is not one: the install would refuse it, so the window
    /// does not offer it. A macOS sound is always saved as a copy under a new name.
    public static func canSaveOver(_ name: String, ownSounds: Set<String>, macOSSounds: Set<String>) -> Bool {
        fileNameBytes(of: name) <= longestNameBytes
            && spelling(of: name, in: ownSounds) != nil && spelling(of: name, in: macOSSounds) == nil
    }

    /// The spelling `names` has of `name`. Two sounds can differ only by case on a volume that tells
    /// case apart, and a set has no order, so the first of them in order is the one given: the same
    /// whatever the set holds them in. The names offered are judged free by this too, so that a name
    /// offered is never one the verdict calls taken: "ß" and "SS" are one name here, though their
    /// lowercased forms differ.
    private static func spelling(of name: String, in names: Set<String>) -> String? {
        names.filter { $0.caseInsensitiveCompare(name) == .orderedSame }.min()
    }
}
