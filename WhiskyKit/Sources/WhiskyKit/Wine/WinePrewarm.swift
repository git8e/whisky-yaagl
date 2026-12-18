//
//  WinePrewarm.swift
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

import Foundation

private final class PrewarmReadiness: @unchecked Sendable {
    private let lock = NSLock()
    private var isReady = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signal() {
        lock.lock()
        guard !isReady else {
            lock.unlock()
            return
        }
        isReady = true
        let pending = waiters
        waiters.removeAll()
        lock.unlock()
        for continuation in pending {
            continuation.resume()
        }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if isReady {
                lock.unlock()
                continuation.resume()
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }
}

private actor WinePrewarmCoordinator {
    static let shared = WinePrewarmCoordinator()

    private struct Entry {
        let token: UUID
        let task: Task<Void, Never>
        let readiness: PrewarmReadiness
    }

    private var entries: [String: Entry] = [:]
    private var launching: Set<String> = []
    private var persistentServers: Set<String> = []

    func task(
        for key: String,
        operation: @escaping @Sendable (PrewarmReadiness) async -> Void
    ) -> Task<Void, Never> {
        if let existing = entries[key] {
            return existing.task
        }

        // A launch can begin while the main interface is preparing the
        // runtime. Do not start a new prewarm in that window.
        if launching.contains(key) {
            return Task {}
        }

        let token = UUID()
        let readiness = PrewarmReadiness()
        let task = Task.detached(priority: .utility) {
            await operation(readiness)
            await WinePrewarmCoordinator.shared.finish(key: key, token: token)
        }
        entries[key] = Entry(token: token, task: task, readiness: readiness)
        return task
    }

    func finish(key: String, token: UUID) {
        guard entries[key]?.token == token else { return }
        entries.removeValue(forKey: key)
    }

    func currentTask(for key: String) -> Task<Void, Never>? {
        entries[key]?.task
    }

    func readiness(for key: String) -> PrewarmReadiness? {
        entries[key]?.readiness
    }

    func beginLaunch(_ key: String) {
        launching.insert(key)
    }

    func endLaunch(_ key: String) {
        launching.remove(key)
    }

    func setPersistentServer(_ persistent: Bool, for key: String) {
        if persistent {
            persistentServers.insert(key)
        } else {
            persistentServers.remove(key)
        }
    }

    func hasPersistentServer(for key: String) -> Bool {
        persistentServers.contains(key)
    }

    func reset(_ key: String) -> Task<Void, Never>? {
        entries[key]?.task.cancel()
        let task = entries.removeValue(forKey: key)?.task
        persistentServers.remove(key)
        return task
    }
}

public extension Wine {
    /// How long the prewarmed wineserver stays alive after its last client
    /// exits. It is long enough to cover the user launching from the main
    /// window, but bounded so an idle server does not live forever.
    private static let prewarmPersistentSeconds = 300

    /// Bring up a persistent wineserver/winedevice before the user presses Play.
    ///
    /// A cold Wine start costs several seconds on Apple Silicon. The main
    /// interface starts this once per bottle: it prepares the isolated runtime,
    /// starts a bounded persistent wineserver, then runs a tiny warm-up command
    /// so the server is initialized and ready for the game. Launches wait for
    /// the entire prewarm, including the warm-up command, to finish: Genshin's
    /// protection treats an extra Wine process in the prefix during early
    /// startup as hostile and exits with code 5. Best-effort; a failed prewarm
    /// never blocks launching.
    static func prewarm(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        let task = await WinePrewarmCoordinator.shared.task(for: key) { readiness in
            // Keep the warm-up command inside the readiness barrier. Starting
            // the game while `wine cmd /c exit` is still alive in the prefix
            // makes Genshin's protection exit with code 5.
            defer { readiness.signal() }
            do {
                try await WineRuntimeManager.ensureIsolatedRuntime(
                    bottle: bottle,
                    baseRuntimeId: bottle.settings.wineRuntimeId
                )
            } catch {
                return
            }
            guard !Task.isCancelled else { return }

            let serverResult = startPersistentWineserver(for: bottle, key: key)
            // A reset (e.g. kill/maintenance) may have cancelled this task
            // while wineserver was starting. Do not repopulate persistent
            // state after reset has already removed it.
            guard !Task.isCancelled else { return }
            switch serverResult {
            case .started, .alreadyRunning:
                // A started or pre-existing server for this prefix is now
                // usable. Mark it persistent so post-game and pre-launch waits
                // do not add the old 8 second idle-exit timeout.
                await WinePrewarmCoordinator.shared.setPersistentServer(true, for: key)
            case .failed:
                await WinePrewarmCoordinator.shared.setPersistentServer(false, for: key)
            }

            guard !Task.isCancelled else { return }
            _ = try? await Wine.runWine(
                ["cmd", "/c", "exit"],
                bottle: bottle,
                environment: ["WINEDEBUG": "-all"],
                log: false
            )
        }

        let timeout = Task {
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            task.cancel()
        }

        await task.value
        timeout.cancel()
    }

    private enum PersistentServerResult {
        case started
        case alreadyRunning
        case failed
    }

    private static func startPersistentWineserver(
        for bottle: Bottle,
        key: String
    ) -> PersistentServerResult {
        let process = Process()
        process.executableURL = WineRuntimeManager.wineserverBinary(bottle: bottle)
        process.arguments = ["-p\(prewarmPersistentSeconds)"]
        process.currentDirectoryURL = process.executableURL?.deletingLastPathComponent()
        process.environment = [
            "WINEPREFIX": bottle.url.path,
            "WHISKY_BOTTLE_ID": key,
            "WINEDEBUG": "-all"
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return .failed
        }
        process.waitUntilExit()
        switch process.terminationStatus {
        case 0:
            return .started
        case 2:
            // wineserver returns 2 when a server is already running for this
            // prefix.
            return .alreadyRunning
        default:
            return .failed
        }
    }

    /// Prevent a new prewarm from starting while a launch is in progress.
    static func beginLaunch(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        await WinePrewarmCoordinator.shared.beginLaunch(key)
    }

    static func endLaunch(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        await WinePrewarmCoordinator.shared.endLaunch(key)
    }

    /// Wait for an in-flight prewarm to finish preparing the runtime,
    /// persistent server, and warm-up command before launching a game or
    /// changing the runtime tree. An extra Wine process in the prefix during
    /// early game startup makes Genshin's protection exit with code 5.
    static func waitForPrewarm(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        guard let readiness = await WinePrewarmCoordinator.shared.readiness(for: key) else {
            return
        }
        await readiness.wait()
    }

    static func hasPersistentPrewarmServer(bottle: Bottle) async -> Bool {
        let key = bottle.url.standardizedFileURL.path
        return await WinePrewarmCoordinator.shared.hasPersistentServer(for: key)
    }

    static func clearPrewarmState(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        if let task = await WinePrewarmCoordinator.shared.reset(key) {
            await task.value
        }
    }
}
