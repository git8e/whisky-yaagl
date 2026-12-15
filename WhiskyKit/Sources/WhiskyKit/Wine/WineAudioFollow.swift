//
//  WineAudioFollow.swift
//  WhiskyKit
//
//  Keep a running game's audio on the macOS system default output device.
//
//  This file is part of Whisky.
//

import Foundation

/// Keeps a running game's audio on the macOS system default output device.
///
/// New runtimes implement this unconditionally in `winecoreaudio.drv`
/// (patch `0016`). Older runtimes fall back to injecting
/// `WhiskyAudioFollow.dylib`; there is no user setting or environment flag.
public enum WineAudioFollow {
    static let dylibName = "WhiskyAudioFollow.dylib"
    private static let environmentKey = "DYLD_INSERT_LIBRARIES"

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

    private static func stripHelper(from environment: inout [String: String]) {
        guard let existing = environment[environmentKey] else { return }
        let entries = existing.split(separator: ":").map(String.init).filter {
            ($0 as NSString).lastPathComponent != dylibName
        }
        if entries.isEmpty {
            environment.removeValue(forKey: environmentKey)
        } else {
            environment[environmentKey] = entries.joined(separator: ":")
        }
    }

    /// Add the compatibility helper for older runtimes.
    ///
    /// Runtimes with the native implementation must never also load the old
    /// dylib: strip it from any inherited environment and return. Older
    /// runtimes always receive the fallback helper; a missing helper is
    /// ignored so unrelated launches are unaffected.
    public static func add(to environment: inout [String: String], bottle: Bottle?) {
        stripHelper(from: &environment)

        let nativeRuntime = bottle.flatMap {
            WineRuntimes.runtime(id: $0.settings.wineRuntimeId)
        }?.nativeAudioFollow == true
        if nativeRuntime { return }

        guard let library = libraryURL() else { return }
        let path = library.path(percentEncoded: false)
        let existing = environment[environmentKey] ?? ""
        environment[environmentKey] = existing.isEmpty ? path : "\(path):\(existing)"
    }
}
