// Sources/AlertAudio/SoundMaker.swift
import Foundation
import NotificationCore

/// Gives a sound that was made from samples, and not from a file, a place in the user's sounds folder as a sound
/// of its own (sound editor phase 2 plan, Rulings 1 and 2).
///
/// What it makes is an ordinary sound: a WAV of 48 kHz float samples, written in the format a saved edit is written
/// in (`SoundEditStore.write`), under a name no sound of the user's has and no macOS sound has. It keeps no record
/// of how it was made, no copy of anything and nothing beside the sound, so that it is opened later as any sound
/// that no recipe belongs to is, and so that an older build meets nothing it does not know.
///
/// It never replaces. Every name that is taken, by a sound of the user's in any letter case and of any type or by one
/// macOS has, is refused before anything is written, and `SoundInstall.install` is called once, with `replacing`
/// false, which asks again under the folder's lock, so that a sound added under the same name in the moment between
/// the two is refused too and not written over. So the step that sets a sound aside, and can lose one, is never one
/// this makes.
///
/// The folder's lock is not taken here. A stopped replace is finished by `SoundInstall`, which takes it for that,
/// and so does the giving of the name. The sweep of the edits of sounds that have gone takes it for each judgement
/// it makes, and the sweep of staged files a crash left takes none: it goes by a file's age alone. The sample
/// writing and the check, which are slow, are made while nothing is held, as saving's are.
///
/// Nothing here is the main actor's: it writes and decodes a whole sound, and is called from a task of its own.
/// The player holds no sound of a name that is new, so there is nothing for it to forget afterwards.
public struct SoundMaker {
    public let library: SoundLibrary
    /// The rename that gives the staged sound its name, handed on to `SoundInstall`. A test makes it fail.
    var move: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }
    /// Called once the name has been asked about, the sound written and checked, and before the install: the moment
    /// in which a sound of the same name may be added by something else. A test adds one from it.
    var beforeTheInstall: () -> Void = {}

    public init(library: SoundLibrary) {
        self.library = library
    }

    /// Installs `samples` as the new sound `name`, and returns the name it was given.
    ///
    /// Refused, with the folder as it was, when the name cannot be a saved sound's, when macOS has a sound of it,
    /// when the user has one of it in any letter case, when the samples cannot be heard (silent, or holding a sample
    /// that is not a finite number) or are more than 30 seconds, and when anything cannot be written or moved. A
    /// sound that a stopped replace set aside is put back first, so that it is asked about as the sound it is.
    public func make(samples: SampleBuffer, as name: String) -> Result<String, SoundSaveFailure> {
        guard SoundInstall.isSafeToSave(name: name) else { return .failure(.badName) }
        // Nothing to hear, and nothing the writer is asked to make a file of.
        guard !samples.isEmpty else { return .failure(.silent) }
        // The check below takes the loudest sample with `max`, which passes over a NaN, so a stray one among samples
        // that can be heard would be kept in a sound that pages someone. Any buffer may be handed in, so it is held here.
        guard samples.channels.allSatisfy({ $0.allSatisfy(\.isFinite) }) else { return .failure(.silent) }
        // The check below refuses a sound of more than 30 seconds too, but only once all of it has been written to
        // the staged file. Asked here, nothing over the limit is written at all.
        guard samples.frameCount <= SoundChecks.Limits.longestFrames else { return .failure(.tooLong) }

        var installer = SoundInstall(library: library)
        installer.move = move
        // First, so that a sound a stopped replace left hidden is asked about as the sound it is.
        installer.recoverSetAsideSounds()
        if let system = library.systemName(matching: name) { return .failure(.systemSound(system)) }
        if let existing = library.customFiles(named: name).first {
            return .failure(.alreadyExists(existing.deletingPathExtension().lastPathComponent))
        }

        let files = FileManager.default
        let folder = library.customDirectory.resolvingSymlinksInPath()
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return .failure(.couldNotWrite(error.localizedDescription))
        }
        SoundInstall.removeStaleStagedCopies(in: folder)
        SoundEditStore.removeOrphanedSidecars(library: library)

        let staged = folder.appendingPathComponent("\(SoundInstall.renderingPrefix)\(UUID().uuidString).wav")
        /// Takes back the staged file, so that a make that fails leaves the folder as it found it.
        func abandon() {
            try? files.removeItem(at: staged)
        }

        do {
            try SoundEditStore.write(samples, to: staged)
            try SoundImport.check(staged)
        } catch let failure as SoundSaveFailure {
            abandon()
            return .failure(failure)
        } catch let refusal as SoundImport.Refusal {
            abandon()
            return .failure(SoundSaveFailure(refusal))
        } catch {
            abandon()
            return .failure(.couldNotWrite(error.localizedDescription))
        }

        beforeTheInstall()
        // The one install, which is rid of the staged file whatever the outcome.
        switch installer.install(staged, as: name, replacing: false) {
        case .failure(let refusal): return .failure(SoundSaveFailure(refusal))
        case .success(let given): return .success(given)
        }
    }
}
