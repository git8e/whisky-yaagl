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

private actor WinePrewarmCoordinator {
    static let shared = WinePrewarmCoordinator()
    private var tasks: [String: Task<Void, Never>] = [:]
    private var launching: Set<String> = []

    func task(
        for key: String,
        operation: @escaping @Sendable () async -> Void
    ) -> Task<Void, Never> {
        if let existing = tasks[key] {
            return existing
        }

        // A pin can appear while the launch path is already preparing the
        // runtime. Do not start a new prewarm in that window.
        if launching.contains(key) {
            return Task {}
        }

        let task = Task.detached(priority: .utility, operation: operation)
        tasks[key] = task
        return task
    }

    func currentTask(for key: String) -> Task<Void, Never>? {
        tasks[key]
    }

    func beginLaunch(_ key: String) {
        launching.insert(key)
    }

    func endLaunch(_ key: String) {
        launching.remove(key)
    }
}

public extension Wine {
    /// Bring up wineserver/winedevice before the user presses Play.
    ///
    /// A cold Wine start costs around 5-7 seconds on Apple Silicon. Starting a
    /// tiny command while the pin grid is visible makes the actual game process
    /// appear in about a second instead. This is best-effort and runs at most
    /// once per bottle per Whisky session.
    static func prewarm(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        let task = await WinePrewarmCoordinator.shared.task(for: key) {
            _ = try? await Wine.runWine(
                ["cmd", "/c", "exit"],
                bottle: bottle,
                environment: ["WINEDEBUG": "-all"],
                log: false
            )
        }

        let timeout = Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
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

    /// Wait for an in-flight prewarm before changing the runtime or starting a
    /// game. Prewarm and launch both prepare the isolated Wine runtime; running
    /// them concurrently can make the first cold start fail.
    static func waitForPrewarm(bottle: Bottle) async {
        let key = bottle.url.standardizedFileURL.path
        guard let task = await WinePrewarmCoordinator.shared.currentTask(for: key) else {
            return
        }
        await task.value
    }
}
