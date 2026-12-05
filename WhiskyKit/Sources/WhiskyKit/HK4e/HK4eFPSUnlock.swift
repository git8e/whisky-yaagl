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

    /// Called before the game is started. Only writes the current settings.
    ///
    /// The helper must not be started before the game: Genshin's protection
    /// treats an extra process in the prefix during early startup as hostile
    /// and exits with code 5. The launch path starts it after the game window
    /// appears instead.
    public static func prepareForLaunch(bottle: Bottle) {
        writeConfig(bottle: bottle)
        if !bottle.settings.hk4eFPSUnlockEnabled {
            clearStatus(bottle: bottle)
        }
    }

    /// Checks the host process list instead of starting another Wine process.
    /// Used to avoid launching an idle helper after a failed game start.
    public static func isGameProcessRunning() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "command"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else {
                return false
            }
            for line in output.split(separator: "\n") {
                let command = line.lowercased()
                // `steam.exe` receives the game path as an argument, so its
                // command line contains `GenshinImpact.exe` too. Only count
                // the actual game process.
                if command.contains("steam.exe") {
                    continue
                }
                if command.contains("genshinimpact.exe") || command.contains("yuanshen.exe") {
                    return true
                }
            }
            return false
        } catch {
            return false
        }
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

            // Wait until the game process has had time to finish its early
            // startup. This also covers fullscreen windows, which may not be
            // visible to CGWindowList on the current Space.
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard bottle.settings.hk4eFPSUnlockEnabled,
                  isGameProcessRunning() else {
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
