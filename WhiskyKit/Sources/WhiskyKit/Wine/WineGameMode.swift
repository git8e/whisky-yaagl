//
//  WineGameMode.swift
//  WhiskyKit
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

import AppKit
import CryptoKit
import Foundation
import os.log

/// Per-game application bundles produced by the Vintner runtime.
///
/// The runtime owns the bundle layout and LaunchServices registration. The app
/// only selects the returned loader for the launch and passes the game's name,
/// icon, and Game Mode preference. Keeping the bundle out of the app also keeps
/// the legacy launch beacon out of the new runtime path.
public enum WineGameMode {
    private static let logger = Logger.wineKit
    private static let helperName = "vintner-gamemode"
    private static let helperLock = NSLock()

    /// Whether this bottle's runtime is bundle-capable, even if the helper is
    /// missing from the installed copy. Launch code uses this to avoid falling
    /// back to the launch beacon for a bundle runtime whose helper failed.
    public static func requiresBundle(for bottle: Bottle) -> Bool {
        guard bottle.settings.wineRuntimeId != WineRuntimes.whiskyDefaultId,
              let runtime = WineRuntimes.runtime(id: bottle.settings.wineRuntimeId) else {
            return false
        }
        return runtime.nativeGameMode == true
    }

    /// Whether this bottle's runtime provides the per-game bundle helper.
    public static func supports(for bottle: Bottle) -> Bool {
        requiresBundle(for: bottle) && helperURL(for: bottle) != nil
    }

    /// Build or refresh the game's bundle and return its loader path.
    ///
    /// This is synchronous and does not start Wine. It is called both when the
    /// user toggles Game Mode in the UI (so the bundle is ready before launch)
    /// and from the launch path as a final guarantee. The lock serializes
    /// toggles and launches that touch the same key directory.
    @discardableResult
    public static func prepareBundle(
        for program: Program,
        bottle: Bottle,
        gameModeEnabled: Bool? = nil
    ) -> URL? {
        helperLock.lock()
        defer { helperLock.unlock() }

        guard supports(for: bottle), let helper = helperURL(for: bottle) else {
            return nil
        }

        let iconURL = writeIcon(for: program)
        let key = stableKey(for: program.url)
        let enabled = gameModeEnabled ?? program.gameModeEnabled
        var arguments = [
            "--exe", program.url.path(percentEncoded: false),
            "--name", program.launchDisplayName,
            "--key", key,
            "--game-mode", enabled ? "1" : "0"
        ]
        if let iconURL {
            arguments += ["--icon", iconURL.path(percentEncoded: false)]
        }

        let process = Process()
        process.executableURL = helper
        process.arguments = arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors

        do {
            try process.run()
        } catch {
            logger.error("Could not start \(helperName): \(error.localizedDescription, privacy: .public)")
            return nil
        }
        process.waitUntilExit()

        let data = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = errors.fileHandleForReading.readDataToEndOfFile()
        if process.terminationStatus != 0 {
            let message = String(data: errorData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            logger.error(
                "Game Mode bundle failed (\(process.terminationStatus)): \(message, privacy: .public)"
            )
            return nil
        }

        let loader = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !loader.isEmpty,
              FileManager.default.isExecutableFile(atPath: loader) else {
            logger.error("Game Mode helper returned no executable loader")
            return nil
        }
        return URL(fileURLWithPath: loader)
    }

    /// Prepare the game's bundle and return the loader the caller should run.
    ///
    /// `environment` receives `WINELOADER` so Wine's child processes re-exec
    /// from the same bundle, plus the small Dock hints consumed by
    /// `winemac.drv`.
    public static func prepare(
        for program: Program,
        bottle: Bottle,
        environment: inout [String: String]
    ) -> URL? {
        guard let loaderURL = prepareBundle(for: program, bottle: bottle) else {
            return nil
        }

        let loader = loaderURL.path(percentEncoded: false)
        environment["WINELOADER"] = loader
        // The launch beacon owns the transient startup Dock tile because its
        // bounce runs independently of Wine's main thread. Leave the native
        // early-tile/bounce hints off so the bundle does not publish a second
        // tile while the beacon is waiting for the first window.
        environment.removeValue(forKey: "WHISKY_DOCK_GAME")
        environment.removeValue(forKey: "WHISKY_DOCK_BOUNCE")
        // The bundle loader lives two directories below the .app root. Wine's
        // unix modules use @loader_path/../../ rpaths and dlopen() some
        // libraries (FreeType, for example) by leaf name, so the runtime's
        // lib directory must be on the fallback search path as well.
        let runtimeLibraryFallback = WineRuntimeManager.effectiveWineRoot(bottle: bottle)
            .appending(path: "lib", directoryHint: .isDirectory)
            .path(percentEncoded: false)
        if let existing = environment["DYLD_FALLBACK_LIBRARY_PATH"], !existing.isEmpty {
            if existing != runtimeLibraryFallback {
                environment["DYLD_FALLBACK_LIBRARY_PATH"] = runtimeLibraryFallback + ":" + existing
            }
        } else {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = runtimeLibraryFallback
        }
        return loaderURL
    }

    private static func helperURL(for bottle: Bottle) -> URL? {
        let helper = WineRuntimeManager.effectiveWineRoot(bottle: bottle)
            .appending(path: "bin", directoryHint: .isDirectory)
            .appending(path: helperName, directoryHint: .notDirectory)
        guard FileManager.default.isExecutableFile(atPath: helper.path(percentEncoded: false)) else {
            return nil
        }
        return helper
    }

    /// Keep the generated icon in Application Support, keyed by the icon data
    /// as well as the executable. A game update that changes its icon gets a
    /// new cache entry instead of reusing the old artwork.
    private static func writeIcon(for program: Program) -> URL? {
        let iconKey = iconCacheKey(for: program)
        let directory = WhiskyPaths.applicationSupportRoot
            .appending(path: "GameModeIcons", directoryHint: .isDirectory)
            .appending(path: iconKey, directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            logger.error("Could not create Game Mode icon cache: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        guard WineLaunchBundle.writeIcon(program.launchIcon, to: directory, fileManager: .default) != nil else {
            return nil
        }
        let icon = directory.appending(path: "AppIcon.icns", directoryHint: .notDirectory)
        return FileManager.default.fileExists(atPath: icon.path(percentEncoded: false)) ? icon : nil
    }

    private static func stableKey(for url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.path(percentEncoded: false).utf8))
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private static func iconCacheKey(for program: Program) -> String {
        var data = Data(program.url.path(percentEncoded: false).utf8)
        data.append(Data("template-v\(AppIconTemplate.revision)".utf8))
        if let tiff = program.launchIcon?.tiffRepresentation {
            data.append(tiff)
        }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
