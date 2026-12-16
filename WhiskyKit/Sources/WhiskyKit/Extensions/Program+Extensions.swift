//
//  Program+Extensions.swift
//  Whisky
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
import AppKit
import os.log

extension Program {
    private func validateTargetFileExists() -> String? {
        let targetPath = self.url.path(percentEncoded: false)
        guard !FileManager.default.fileExists(atPath: targetPath) else { return nil }
        return String(localized: "error.fileNotFound") + "\n\n" + targetPath
    }

    public func run() {
        if NSEvent.modifierFlags.contains(.shift) {
            self.runInTerminal()
        } else {
            self.runInWine()
        }
    }

    func runInWine() {
        if let missingMessage = validateTargetFileExists() {
            Task { @MainActor in
                self.isLaunching = false
                self.lastExitCode = nil
                self.showRunError(message: missingMessage)
            }
            return
        }

        let arguments = settings.arguments.split { $0.isWhitespace }.map(String.init)
        let environment = generateEnvironment()
        let hk4eExe = bottle.settings.hk4eGameExecutableURL
        let napExe = bottle.settings.napGameExecutableURL
        let hkrpgExe = bottle.settings.hkrpgGameExecutableURL
        let usesGamePatch = hk4eExe?.isSameFile(as: url) == true
            || napExe?.isSameFile(as: url) == true
            || hkrpgExe?.isSameFile(as: url) == true
        let windowSnapshot = usesGamePatch ? WineWindowSnapshot.capture() : nil
        let launchStartedAt = Date()

        // The HoYoPlay interceptor must ignore a game that Whisky itself is
        // starting; it is already using the patched launch path.
        HoYoPlayLaunch.markGameLaunchOwned(self.url, owned: true)

        Task.detached(priority: .userInitiated) {
            defer { HoYoPlayLaunch.markGameLaunchOwned(self.url, owned: false) }
            await MainActor.run {
                self.isLaunching = true
                self.hasVisibleWindow = false
                self.lastExitCode = nil
            }

            do {
                try await Wine.withLogSession(for: self.bottle) {
                    let timeline = LaunchTimeline(
                        startDate: launchStartedAt,
                        label: self.url.lastPathComponent
                    )
                    timeline.mark("launch requested")

                    // The game patch waits for the real game process/host to
                    // exit, but the window can appear much earlier. Stop the
                    // spinner when the window is actually visible while keeping
                    // `isLaunching` set so a second click cannot start another
                    // game instance. Use a generous timeout so slow asset or
                    // shader loading does not look like a failed launch.
                    var windowWatcher: Task<Void, Never>?
                    if let windowSnapshot {
                        windowWatcher = Task {
                            let appeared = await WineWindowSnapshot.waitForNewWindow(
                                since: windowSnapshot,
                                timeout: 180
                            )
                            timeline.mark(appeared ? "first game window visible" : "game window wait timed out")
                            await MainActor.run {
                                if self.isLaunching {
                                    self.hasVisibleWindow = true
                                }
                            }
                        }
                    }
                    defer { windowWatcher?.cancel() }

                    // Get the Dock tile bouncing before any prewarm wait or
                    // runtime/patch IO. The beacon runs out-of-process, so it
                    // keeps bouncing even when Wine's main thread is busy.
                    let beacon = WineLaunchBundle.launch(
                        for: self.url,
                        displayName: self.launchDisplayName,
                        icon: self.launchIcon,
                        timeout: usesGamePatch ? 180 : 90
                    )
                    timeline.mark(
                        beacon == nil ? "launch beacon unavailable" : "launch beacon requested"
                    )

                    do {
                        // An eager Game Mode toggle may still be refreshing
                        // the per-game bundle; finish it before launching so
                        // the helper is never run concurrently for the same
                        // bundle key.
                        await self.waitForGameModePreparation()
                        timeline.mark("Game Mode preparation ready")

                        // The main interface starts a Wine prewarm in the
                        // background. Block a new prewarm while this launch
                        // prepares the runtime; the game patch waits for one
                        // that started before this point.
                        await Wine.beginLaunch(bottle: self.bottle)
                        timeline.mark("beginLaunch complete")

                        if hk4eExe?.isSameFile(as: self.url) == true {
                            try await HK4ePatch.applyAndRun(
                                program: self,
                                args: arguments,
                                environment: environment,
                                timeline: timeline,
                                beacon: beacon
                            )
                        } else if napExe?.isSameFile(as: self.url) == true {
                            try await NAPPatch.applyAndRun(
                                program: self,
                                args: arguments,
                                environment: environment,
                                timeline: timeline,
                                beacon: beacon
                            )
                        } else if hkrpgExe?.isSameFile(as: self.url) == true {
                            try await HKRPGPatch.applyAndRun(
                                program: self,
                                args: arguments,
                                environment: environment,
                                timeline: timeline,
                                beacon: beacon
                            )
                        } else {
                            try await Wine.runProgram(
                                at: self.url,
                                args: arguments,
                                bottle: self.bottle,
                                environment: environment,
                                timeline: timeline,
                                beacon: beacon
                            )
                        }
                        timeline.mark("launch returned")
                    } catch {
                        beacon?.stop()
                        timeline.mark("launch failed: \(error.localizedDescription)")
                        throw error
                    }
                }
                await MainActor.run {
                    self.isLaunching = false
                    self.lastExitCode = 0
                }
            } catch {
                let exitCode = (error as? HK4ePatchError).flatMap { err in
                    if case .gameExited(let code) = err { return code }
                    return nil
                } ?? (error as? NAPPatchError).flatMap { err in
                    if case .gameExited(let code) = err { return code }
                    return nil
                } ?? (error as? HKRPGPatchError).flatMap { err in
                    if case .gameExited(let code) = err { return code }
                    return nil
                }

                await MainActor.run {
                    self.isLaunching = false
                    self.hasVisibleWindow = false
                    self.lastExitCode = exitCode
                    self.showRunError(message: error.localizedDescription, exitCode: exitCode)
                }
            }

            await Wine.endLaunch(bottle: self.bottle)
        }
    }

    public func generateTerminalCommand() -> String {
        return Wine.generateRunCommand(
            at: self.url, bottle: bottle, args: settings.arguments, environment: generateEnvironment()
        )
    }

    public func runInTerminal() {
        if let missingMessage = validateTargetFileExists() {
            Task { @MainActor in
                self.showRunError(message: missingMessage)
            }
            return
        }

        let wineCmd = generateTerminalCommand().replacingOccurrences(of: "\\", with: "\\\\")

        let script = """
        tell application "Terminal"
            activate
            do script "\(wineCmd)"
        end tell
        """

        Task.detached(priority: .userInitiated) {
            var error: NSDictionary?
            guard let appleScript = NSAppleScript(source: script) else { return }
            appleScript.executeAndReturnError(&error)

            if let error = error {
                Logger.wineKit.error("Failed to run terminal script \(error)")
                guard let description = error["NSAppleScriptErrorMessage"] as? String else { return }
                await self.showRunError(message: String(describing: description))
            }
        }
    }

    @MainActor private func showRunError(message: String, exitCode: Int? = nil) {
        let alert = NSAlert()
        alert.messageText = String(localized: "alert.message")
        var informativeText = String(localized: "alert.info")
        + " \(self.url.lastPathComponent): "
        + message

        if exitCode == 5 {
            informativeText += "\n\n" + String(localized: "alert.errorCode5Hint")
        }

        alert.informativeText = informativeText

        let latestLogURL = Wine.latestLogFileURL()

        alert.alertStyle = .critical

        if latestLogURL != nil {
            alert.addButton(withTitle: String(localized: "button.openLatestLog"))
        }
        alert.addButton(withTitle: String(localized: "button.ok"))
        let response = alert.runModal()

        if response == .alertFirstButtonReturn, let latestLogURL {
            NSWorkspace.shared.open(latestLogURL)
        }
    }
}
