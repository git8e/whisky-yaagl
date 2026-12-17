//
//  HK4eFPSUnlock.swift
//  WhiskyKit
//

import Foundation
import os.log

/// Controls the in-process Genshin Impact frame-rate worker shipped by
/// Vintner runtimes that advertise `inProcessFPS` (currently r12 and later).
public enum HK4eFPSUnlock {
    public enum State: String, Codable, Sendable {
        case disabled
        case waiting
        case attached
        case restoring
        case error
        case gameExited
    }

    public struct Config: Codable, Sendable {
        public var enabled: Bool
        public var targetFps: Int
        public var powerSave: Bool

        public init(enabled: Bool, targetFps: Int, powerSave: Bool) {
            self.enabled = enabled
            self.targetFps = min(max(targetFps, 30), 240)
            self.powerSave = powerSave
        }
    }

    public struct Status: Codable, Sendable {
        public var state: State
        public var pid: Int
        public var currentFps: Int
        public var originalFps: Int
        public var version: String?
        public var message: String?
    }

    private static let workDirectoryName = "HK4e"

    public static func workDirectory(bottle: Bottle) -> URL {
        bottle.url.appending(path: workDirectoryName, directoryHint: .isDirectory)
    }

    public static func configURL(bottle: Bottle) -> URL {
        workDirectory(bottle: bottle).appending(path: "fps-unlock.config.json", directoryHint: .notDirectory)
    }

    public static func statusURL(bottle: Bottle) -> URL {
        workDirectory(bottle: bottle).appending(path: "fps-unlock.status.json", directoryHint: .notDirectory)
    }

    public static func logURL(bottle: Bottle) -> URL {
        workDirectory(bottle: bottle).appending(path: "fps-unlock.log", directoryHint: .notDirectory)
    }

    public static func currentConfig(bottle: Bottle) -> Config {
        Config(
            enabled: bottle.settings.hk4eFPSUnlockEnabled,
            targetFps: bottle.settings.hk4eFPSUnlockTarget,
            powerSave: bottle.settings.hk4eFPSUnlockPowerSave
        )
    }

    /// Writes the current UI settings. The in-process worker polls this file,
    /// so changing the target while the game is running takes effect without a
    /// restart.
    @discardableResult
    public static func writeConfig(bottle: Bottle) -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: workDirectory(bottle: bottle),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(currentConfig(bottle: bottle))
            let url = configURL(bottle: bottle)
            if (try? Data(contentsOf: url)) == data {
                return true
            }
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            Logger.wineKit.error("Could not write HK4e FPS unlock config: \(error.localizedDescription)")
            return false
        }
    }

    public static func readStatus(bottle: Bottle) -> Status? {
        do {
            let url = statusURL(bottle: bottle)
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
                return nil
            }
            return try JSONDecoder().decode(Status.self, from: Data(contentsOf: url))
        } catch {
            return nil
        }
    }

    /// Reads the on-disk config. The launch path and the UI can hold different
    /// `Bottle` instances, so the file is the source of truth.
    private static func storedConfig(bottle: Bottle) -> Config? {
        guard let data = try? Data(contentsOf: configURL(bottle: bottle)) else {
            return nil
        }
        return try? JSONDecoder().decode(Config.self, from: data)
    }

    private static func isEnabled(bottle: Bottle) -> Bool {
        if let config = storedConfig(bottle: bottle) {
            return config.enabled
        }
        return bottle.settings.hk4eFPSUnlockEnabled
    }

    public static func clearStatus(bottle: Bottle) {
        try? FileManager.default.removeItem(at: statusURL(bottle: bottle))
    }

    /// True when the selected runtime advertises the in-process FPS worker.
    public static func supportsInProcess(bottle: Bottle) -> Bool {
        WineRuntimes.runtime(id: bottle.settings.wineRuntimeId)?.inProcessFPS == true
    }

    /// Adds the environment contract used by the in-process worker. The
    /// launcher only sets it for the game process, so other Wine processes in
    /// the prefix never start the worker.
    public static func applyEnvironment(bottle: Bottle, environment: inout [String: String]) {
        guard bottle.settings.hk4eFPSUnlockEnabled,
              supportsInProcess(bottle: bottle) else {
            return
        }
        environment["HK4E_FPS_UNLOCK"] = "1"
        environment["HK4E_FPS_CONFIG"] = winePath(configURL(bottle: bottle))
        environment["HK4E_FPS_STATUS"] = winePath(statusURL(bottle: bottle))
        environment["HK4E_FPS_LOG"] = winePath(logURL(bottle: bottle))
    }

    /// Writes the current settings before launch. The actual frame-rate change
    /// is performed by the in-process worker inside the game process.
    public static func prepareForLaunch(bottle: Bottle) {
        writeConfig(bottle: bottle)
        guard isEnabled(bottle: bottle),
              supportsInProcess(bottle: bottle) else {
            clearStatus(bottle: bottle)
            return
        }
        clearStatus(bottle: bottle)
    }

    /// Applies a UI change immediately. The in-process worker polls the config
    /// file; disabling clears the stale status written by a previous run.
    public static func applyConfiguration(bottle: Bottle) {
        writeConfig(bottle: bottle)
        if !isEnabled(bottle: bottle) || !supportsInProcess(bottle: bottle) {
            clearStatus(bottle: bottle)
        }
    }

    private static func winePath(_ url: URL) -> String {
        "Z:" + url.path(percentEncoded: false).replacingOccurrences(of: "/", with: "\\")
    }
}
