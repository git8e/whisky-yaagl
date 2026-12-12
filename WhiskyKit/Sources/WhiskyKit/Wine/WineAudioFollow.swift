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

/// Keeps a running game's audio on the macOS system default output device.
///
/// New runtimes implement this in `winecoreaudio.drv` (patch `0016`). Older
/// runtimes fall back to injecting `WhiskyAudioFollow.dylib`. The feature is
/// controlled by the per-bottle `audioFollowEnabled` setting and is off by
/// default. The launcher always sets `WHISKY_AUDIO_FOLLOW` (old runtimes ignore
/// it) so the setting also wins for a newer runtime whose manifest has not been
/// refreshed yet.
public enum WineAudioFollow {
    static let dylibName = "WhiskyAudioFollow.dylib"
    private static let environmentKey = "DYLD_INSERT_LIBRARIES"
    private static let nativeEnvironmentKey = "WHISKY_AUDIO_FOLLOW"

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

    /// Append the helper to `DYLD_INSERT_LIBRARIES` when the feature is on.
    ///
    /// This mirrors the Dock icon template injection so both libraries can
    /// coexist in the same process.
    public static func add(to environment: inout [String: String], bottle: Bottle?) {
        let nativeRuntime = bottle.flatMap {
            WineRuntimes.runtime(id: $0.settings.wineRuntimeId)
        }?.nativeAudioFollow == true
        let enabled = isEnabled(for: bottle)

        // A caller may hand us an environment that already contains the
        // fallback helper (for example after switching runtimes). Remove it so
        // the native and fallback implementations can never run together.
        stripHelper(from: &environment)

        if nativeRuntime {
            environment[nativeEnvironmentKey] = enabled ? "1" : "0"
            if let debug = ProcessInfo.processInfo.environment["WHISKY_AUDIO_FOLLOW_DEBUG"],
               !debug.isEmpty,
               debug != "0" {
                environment["WHISKY_AUDIO_FOLLOW_DEBUG"] = "1"
            }
            return
        }

        // Unknown/newer runtimes may contain the native follower even when the
        // manifest has not been refreshed yet. Keep the setting authoritative
        // and make sure a fallback dylib and the native path never both act.
        if !enabled {
            environment[nativeEnvironmentKey] = "0"
            return
        }
        environment[nativeEnvironmentKey] = "0"
        guard let library = libraryURL() else { return }

        let path = library.path(percentEncoded: false)
        let existing = environment[environmentKey] ?? ""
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
