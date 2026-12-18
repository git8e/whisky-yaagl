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

    func reset(_ key: String) -> Task<Void, Never>? {
        entries[key]?.task.cancel()
        return entries.removeValue(forKey: key)?.task
    }
}

public extension Wine {
    /// Warm Wine's runtime and services before the user presses Play.
    ///
    /// A cold Wine start costs several seconds on Apple Silicon. The main
    /// interface starts this once per bottle: it prepares the isolated runtime
    /// and runs a tiny command so Wine's services are initialized. The warm-up
    /// command must finish, and its wineserver must exit, before a game starts:
    /// Genshin's protection treats a pre-existing Wine process in the prefix
    /// during early startup as hostile and exits with code 5. Best-effort; a
    /// failed prewarm never blocks launching.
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

    /// Prevent a new prewarm from starting while a launch is in progress.
    static func beginLaunch(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        await WinePrewarmCoordinator.shared.beginLaunch(key)
    }

    static func endLaunch(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        await WinePrewarmCoordinator.shared.endLaunch(key)
    }

    /// Wait for an in-flight prewarm to finish preparing the runtime and its
    /// warm-up command before launching a game or changing the runtime tree.
    /// An extra Wine process in the prefix during early game startup makes
    /// Genshin's protection exit with code 5.
    static func waitForPrewarm(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        guard let readiness = await WinePrewarmCoordinator.shared.readiness(for: key) else {
            return
        }
        await readiness.wait()
    }

    static func clearPrewarmState(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        if let task = await WinePrewarmCoordinator.shared.reset(key) {
            await task.value
        }
    }
}
