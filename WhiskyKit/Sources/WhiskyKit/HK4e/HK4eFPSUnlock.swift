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

    private static let monitorLock = NSLock()
    private nonisolated(unsafe) static var monitorTask: Task<Void, Never>?
    private nonisolated(unsafe) static var monitorBottleURL: URL?
    private nonisolated(unsafe) static var monitorGeneration: UInt64 = 0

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

    /// Reads the on-disk config. The launch path and the UI can hold different
    /// `Bottle` instances, so the file is the source of truth for background
    /// monitors.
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

    /// Called before the game is started. Writes the current settings and
    /// starts a host-side monitor. The helper must not be started before the
    /// game: Genshin's protection treats an extra process in the prefix during
    /// early startup as hostile and exits with code 5. The monitor waits for
    /// the real game process and then starts the helper after a short delay.
    public static func prepareForLaunch(bottle: Bottle) {
        writeConfig(bottle: bottle)
        guard isEnabled(bottle: bottle) else {
            clearStatus(bottle: bottle)
            stopMonitoring()
            return
        }
        clearStatus(bottle: bottle)
        startMonitoring(bottle: bottle)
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

    /// Applies a UI change immediately. Enabling starts the host-side monitor;
    /// it starts the helper once the game is running. Disabling asks an
    /// already-running helper to restore the original value and exit.
    public static func applyConfiguration(bottle: Bottle) {
        writeConfig(bottle: bottle)
        guard isEnabled(bottle: bottle) else {
            clearStatus(bottle: bottle)
            stopMonitoring()
            return
        }
        startMonitoring(bottle: bottle)
    }

    /// Watches for the game process on the host. This deliberately does not use
    /// `tasklist.exe`: the game process may not be visible inside Wine yet, and
    /// the UI and launch paths can hold different `Bottle` instances. The config
    /// file is used as the source of truth for whether the feature is enabled.
    private static func startMonitoring(bottle: Bottle) {
        guard isEnabled(bottle: bottle) else {
            stopMonitoring()
            return
        }

        monitorLock.lock()
        if monitorBottleURL == bottle.url, monitorTask != nil {
            monitorLock.unlock()
            return
        }
        monitorTask?.cancel()
        monitorGeneration &+= 1
        let generation = monitorGeneration
        monitorBottleURL = bottle.url
        Logger.wineKit.info("HK4e FPS monitor started")
        let task = Task.detached(priority: .utility) {
            let deadline = Date().addingTimeInterval(15 * 60)
            var gameSeenAt: Date?

            while !Task.isCancelled && Date() < deadline {
                guard isEnabled(bottle: bottle) else { break }

                if isGameProcessRunning() {
                    if gameSeenAt == nil {
                        gameSeenAt = Date()
                    }
                    if let gameSeenAt,
                       Date().timeIntervalSince(gameSeenAt) >= 15 {
                        if isEnabled(bottle: bottle), isGameProcessRunning() {
                            Logger.wineKit.info("HK4e FPS helper starting after game startup delay")
                            startHelperIfNeeded(bottle: bottle)
                        }
                        break
                    }
                } else {
                    gameSeenAt = nil
                }

                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }

            finishMonitoring(generation: generation)
        }
        monitorTask = task
        monitorLock.unlock()
    }

    private static func finishMonitoring(generation: UInt64) {
        monitorLock.lock()
        if monitorGeneration == generation {
            monitorTask = nil
            monitorBottleURL = nil
        }
        monitorLock.unlock()
    }

    private static func stopMonitoring() {
        monitorLock.lock()
        monitorGeneration &+= 1
        monitorTask?.cancel()
        monitorTask = nil
        monitorBottleURL = nil
        monitorLock.unlock()
    }

    public static func startHelperIfNeeded(bottle: Bottle) {
        guard isEnabled(bottle: bottle) else {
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
