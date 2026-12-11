// Sources/AlertAudio/SoundPartReader.swift
import AVFoundation
import Foundation
import NotificationCore

/// Reads a sound a rule could name, the user's own or one of macOS's, as plain samples, to be a part of a joined sound
/// (sound editor phase 2 plan, Task 7).
///
/// It only reads. Nothing is written, copied or renamed, in the user's folder or anywhere, and what it hands back is
/// what an alert of the sound would play: the file decoded whole and brought to 48 kHz stereo float by
/// `SoundDecoding`, as the player and the sound editor decode. A sound longer than an alert may be is refused before
/// any of it is read, and one that is not there is said to be gone.
///
/// The sound is looked up and its file opened while nothing is renaming in the folder, as the player and the editor do
/// (`SoundInstall.whileTheFolderIsUntouched`), so that a sound being replaced at that moment is not looked up in the
/// gap between the two renames. It is read after, outside the lock: an open file is not lost when its name is taken.
///
/// Nothing here is the main actor's: it decodes a whole sound, and is called from a task of its own.
public struct SoundPartReader: Sendable {
    public let library: SoundLibrary

    public init(library: SoundLibrary) {
        self.library = library
    }

    /// The sound a rule would name `name`, as samples.
    public func read(_ name: String) -> Result<SampleBuffer, SoundPartFailure> {
        let opened: Result<AVAudioFile, SoundPartFailure> = SoundInstall.whileTheFolderIsUntouched {
            guard let url = library.url(for: name) else { return .failure(.gone) }
            do {
                return .success(try SoundDecoding.open(url))
            } catch SoundDecoding.Failure.unreadable(let reason) {
                return .failure(.unreadable(reason))
            } catch {
                return .failure(.unreadable(error.localizedDescription))
            }
        }
        do {
            return .success(try SoundDecoding.samples(of: try opened.get(), maximumSeconds: AlertPlayer.maximumSeconds,
                                                      maximumDecodedBytes: SoundImport.maximumDecodedBytes))
        } catch let failure as SoundPartFailure {
            return .failure(failure)
        } catch SoundDecoding.Failure.tooLong {
            return .failure(.tooLong)
        } catch SoundDecoding.Failure.unreadable(let reason) {
            return .failure(.unreadable(reason))
        } catch {
            return .failure(.unreadable(error.localizedDescription))
        }
    }
}
