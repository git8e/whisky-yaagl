//
//  HK4eFPSUnlock.swift
//  WhiskyKit
//

import Foundation
import os.log

/// Controls the native helper that changes the Genshin Impact frame-rate cap.
///
/// The helper only runs while the feature is enabled. Whisky communicates with
/// it through files in the bottle's `HK4e` directory, so the helper can keep
/// working while the game is running and can be controlled without restarting.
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

    private static let helperResourceName = "hk4e-fps-unlock"
    private static let workDirectoryName = "HK4e"

    public static var helperURL: URL? {
        Bundle.module.url(forResource: helperResourceName, withExtension: "exe")
    }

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

    /// Writes the current UI settings. The helper polls this file, so changing
    /// the target while the game is running takes effect without a restart.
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
            try data.write(to: configURL(bottle: bottle), options: .atomic)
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

    public static func clearStatus(bottle: Bottle) {
        try? FileManager.default.removeItem(at: statusURL(bottle: bottle))
    }

    /// Called before the game is started. The helper is only launched when the
    /// feature is enabled; with the feature off no helper process is created.
    public static func prepareForLaunch(bottle: Bottle) {
        writeConfig(bottle: bottle)
        guard bottle.settings.hk4eFPSUnlockEnabled else {
            clearStatus(bottle: bottle)
            return
        }
        startHelperIfNeeded(bottle: bottle)
    }

    /// Applies a UI change immediately. Enabling starts the helper only when the
    /// game is already running; otherwise it is started with the next game
    /// launch. Disabling asks an already-running helper to restore the original
    /// value and exit.
    public static func applyConfiguration(bottle: Bottle) {
        writeConfig(bottle: bottle)
        guard bottle.settings.hk4eFPSUnlockEnabled else {
            clearStatus(bottle: bottle)
            return
        }

        Task {
            guard await isGameRunning(bottle: bottle) else {
                clearStatus(bottle: bottle)
                return
            }
            startHelperIfNeeded(bottle: bottle)
        }
    }

    public static func isGameRunning(bottle: Bottle) async -> Bool {
        do {
            let output = try await Wine.runWine(["tasklist.exe"], bottle: bottle)
            let lowercased = output.lowercased()
            return lowercased.contains("genshinimpact.exe") || lowercased.contains("yuanshen.exe")
        } catch {
            return false
        }
    }

    public static func startHelperIfNeeded(bottle: Bottle) {
        guard bottle.settings.hk4eFPSUnlockEnabled else {
            return
        }
        guard let helperURL else {
            Logger.wineKit.error("HK4e FPS unlock helper is missing from the app resources")
            return
        }

        let config = winePath(configURL(bottle: bottle))
        let status = winePath(statusURL(bottle: bottle))
        let log = winePath(logURL(bottle: bottle))
        let instance = bottle.url.lastPathComponent

        Task.detached(priority: .utility) {
            do {
                let stream = try Wine.runWineProcess(
                    name: "hk4e-fps-unlock",
                    args: [
                        helperURL.path(percentEncoded: false),
                        "--config", config,
                        "--status", status,
                        "--log", log,
                        "--instance", instance
                    ],
                    bottle: bottle
                )
                for await _ in stream {}
            } catch {
                Logger.wineKit.error(
                    "Could not start HK4e FPS unlock helper: \(error.localizedDescription)"
                )
            }
        }
    }

    private static func winePath(_ url: URL) -> String {
        "Z:" + url.path(percentEncoded: false).replacingOccurrences(of: "/", with: "\\")
    }
}
