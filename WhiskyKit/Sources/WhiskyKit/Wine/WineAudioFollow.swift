//
//  WineAudioFollow.swift
//  WhiskyKit
//
//  Experimental, opt-in support for keeping a running game's audio on the
//  macOS system default output device.
//
//  This file is part of Whisky.
//

import Foundation

/// Injects `WhiskyAudioFollow.dylib` into the Wine process so a running game
/// follows the macOS system default output device.
///
/// The feature is controlled by the per-bottle `audioFollowEnabled` setting and
/// is off by default. When it is off, or the dylib cannot be found, the Wine
/// environment is left completely untouched. This is a deliberately
/// conservative path so an unfinished shim can never break a normal launch.
public enum WineAudioFollow {
    static let dylibName = "WhiskyAudioFollow.dylib"
    private static let environmentKey = "DYLD_INSERT_LIBRARIES"

    /// Whether the helper should be injected for this bottle.
    public static func isEnabled(for bottle: Bottle?) -> Bool {
        bottle?.settings.audioFollowEnabled ?? false
    }

    /// The helper inside the app bundle, if it was built and shipped.
    static func libraryURL() -> URL? {
        let candidates = [
            Bundle.main.bundleURL
                .appending(path: "Contents", directoryHint: .isDirectory)
                .appending(path: "Resources", directoryHint: .isDirectory)
                .appending(path: dylibName),
            Bundle.main.resourceURL?.appending(path: dylibName)
        ].compactMap { $0 }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    /// Append the helper to `DYLD_INSERT_LIBRARIES` when the feature is on.
    ///
    /// This mirrors the Dock icon template injection so both libraries can
    /// coexist in the same process.
    public static func add(to environment: inout [String: String], bottle: Bottle?) {
        guard isEnabled(for: bottle), let library = libraryURL() else {
            return
        }

        let path = library.path(percentEncoded: false)
        let existing = environment[environmentKey] ?? ""
        let entries = existing.split(separator: ":").map(String.init)
        guard !entries.contains(path) else {
            return
        }

        environment[environmentKey] = existing.isEmpty ? path : "\(path):\(existing)"

        // Optional diagnostics: pass the debug flag through to the Wine session
        // log when the user starts the launcher with it set.
        if let debug = ProcessInfo.processInfo.environment["WHISKY_AUDIO_FOLLOW_DEBUG"],
           !debug.isEmpty,
           debug != "0" {
            environment["WHISKY_AUDIO_FOLLOW_DEBUG"] = "1"
        }
    }
}
