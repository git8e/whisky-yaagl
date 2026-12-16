//
//  Wine.swift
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

import Darwin
import Foundation
import os.log

public class Wine {
    @TaskLocal public static var currentLogSessionURL: URL?

    /// URL to the installed `DXVK` folder
    private static let dxvkFolder: URL = WhiskyWineInstaller.libraryFolder.appending(path: "DXVK")
    /// Path to the default `wine64` binary
    private static let defaultWineBinary: URL = WhiskyWineInstaller.binFolder.appending(path: "wine64")
    /// Path to the default `wineserver` binary
    private static let defaultWineserverBinary: URL = WhiskyWineInstaller.binFolder.appending(path: "wineserver")

    /// Run a process on a executable file given by the `executableURL`
    private static func runProcess(
        name: String? = nil, args: [String], environment: [String: String], executableURL: URL, directory: URL? = nil,
        fileHandle: FileHandle?
    ) throws -> AsyncStream<ProcessOutput> {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = args
        process.currentDirectoryURL = directory ?? executableURL.deletingLastPathComponent()
        process.environment = environment
        process.qualityOfService = .userInitiated

        return try process.runStream(
            name: name ?? args.joined(separator: " "), fileHandle: fileHandle
        )
    }

    /// Run a `wine` process with the given arguments and environment variables returning a stream of output
    private static func runWineProcess(
        name: String? = nil, args: [String], environment: [String: String] = [:],
        executableURL: URL = defaultWineBinary, directory: URL? = nil,
        fileHandle: FileHandle?
    ) throws -> AsyncStream<ProcessOutput> {
        return try runProcess(
            name: name, args: args, environment: environment, executableURL: executableURL,
            directory: directory,
            fileHandle: fileHandle
        )
    }

    /// Run a `wineserver` process with the given arguments and environment variables returning a stream of output
    private static func runWineserverProcess(
        name: String? = nil, args: [String], environment: [String: String] = [:],
        executableURL: URL = defaultWineserverBinary,
        fileHandle: FileHandle?
    ) throws -> AsyncStream<ProcessOutput> {
        return try runProcess(
            name: name, args: args, environment: environment, executableURL: executableURL,
            fileHandle: fileHandle
        )
    }

    /// Run a `wine` process with the given arguments and environment variables returning a stream of output
    public static func runWineProcess(
        name: String? = nil, args: [String], bottle: Bottle, environment: [String: String] = [:],
        directory: URL? = nil, executableURL: URL? = nil
    ) throws -> AsyncStream<ProcessOutput> {
        let fileHandle = try makeFileHandle()
        if Self.currentLogSessionURL == nil {
            fileHandle.writeApplicaitonInfo()
            fileHandle.writeInfo(for: bottle)
        }

        let wineBinary = executableURL ?? WineRuntimeManager.wineBinary(bottle: bottle)

        return try runWineProcess(
            name: name, args: args,
            environment: constructWineEnvironment(for: bottle, environment: environment),
            executableURL: wineBinary,
            directory: directory,
            fileHandle: fileHandle
        )
    }

    /// Run a `wineserver` process with the given arguments and environment variables returning a stream of output
    public static func runWineserverProcess(
        name: String? = nil, args: [String], bottle: Bottle, environment: [String: String] = [:]
    ) throws -> AsyncStream<ProcessOutput> {
        let fileHandle = try makeFileHandle()
        if Self.currentLogSessionURL == nil {
            fileHandle.writeApplicaitonInfo()
            fileHandle.writeInfo(for: bottle)
        }

        let wineserverBinary = WineRuntimeManager.wineserverBinary(bottle: bottle)

        return try runWineserverProcess(
            name: name, args: args,
            environment: constructWineServerEnvironment(for: bottle, environment: environment),
            executableURL: wineserverBinary,
            fileHandle: fileHandle
        )
    }

    /// Execute a `wine start /unix {url}` command returning the output result
    public static func runProgram(
        at url: URL,
        args: [String] = [],
        bottle: Bottle,
        environment: [String: String] = [:],
        timeline: LaunchTimeline? = nil,
        beacon: WineLaunchBundle? = nil
    ) async throws {
        if currentLogSessionURL != nil {
            try await runProgramInSession(
                at: url,
                args: args,
                bottle: bottle,
                environment: environment,
                timeline: timeline,
                beacon: beacon
            )
        } else {
            try await withLogSession(for: bottle) {
                try await runProgramInSession(
                    at: url,
                    args: args,
                    bottle: bottle,
                    environment: environment,
                    timeline: timeline,
                    beacon: beacon
                )
            }
        }
    }

    private static func runProgramInSession(
        at url: URL,
        args: [String],
        bottle: Bottle,
        environment: [String: String],
        timeline: LaunchTimeline?,
        beacon: WineLaunchBundle?
    ) async throws {
        let timeline = timeline ?? LaunchTimeline(label: url.lastPathComponent)
        timeline.mark("program launch requested")

        let launchedProgram = bottle.programs
            .first(where: { $0.url.isSameFile(as: url) })

        // Direct callers (installers, files, launch buttons) do not go through
        // Program.runInWine(), so start their beacon here before any wait or
        // runtime preparation. A caller that already started one passes it in.
        var activeBeacon = beacon
        if activeBeacon == nil {
            activeBeacon = WineLaunchBundle.launch(
                for: url,
                displayName: launchedProgram?.launchDisplayName,
                icon: launchedProgram?.launchIcon,
                timeout: 90
            )
            timeline.mark(
                activeBeacon == nil ? "launch beacon unavailable" : "launch beacon requested"
            )
        }

        timeline.mark("waiting for prewarm")
        await waitForPrewarm(bottle: bottle)
        timeline.mark("prewarm ready; waiting for wineserver")
        await waitForWineserverToExitIfIdle(bottle: bottle)
        timeline.mark("wineserver check complete")
        // The main interface prewarm normally prepared this already, but a
        // launch must not depend on that view having appeared.
        try await WineRuntimeManager.ensureIsolatedRuntime(
            bottle: bottle,
            baseRuntimeId: bottle.settings.wineRuntimeId
        )
        timeline.mark("isolated runtime ready")

        var launchEnvironment = environment
        let gameModeLoader: URL?
        if let launchedProgram {
            gameModeLoader = WineGameMode.prepare(
                for: launchedProgram,
                bottle: bottle,
                environment: &launchEnvironment
            )
        } else {
            gameModeLoader = nil
        }
        _ = WineDockIcon.prepare(
            for: bottle,
            gameModeLoader: gameModeLoader,
            displayName: launchedProgram?.launchDisplayName,
            environment: &launchEnvironment
        )
        timeline.mark("Game Mode bundle ready")

        if bottle.settings.dxvk {
            try enableDXVK(bottle: bottle)
        }

        let isLauncher = HoYoPlayLaunch.isLauncher(at: url)
        if isLauncher {
            // A hidden/stale HYP process keeps HoYoPlay's singleton and makes a
            // new launch silently exit without showing its window.
            timeline.mark("checking stale launcher processes")
            HoYoPlayLaunch.terminateStaleLauncherProcesses()
            timeline.mark("stale launcher check complete")
        }

        var arguments = args
        if usesDXMT(bottle: bottle) {
            let extraArguments = HoYoPlayLaunch.additionalArguments(for: url, existing: arguments)
            if !extraArguments.isEmpty {
                arguments += extraArguments
            }
        }

        // Snapshot before the helper starts, so only a new visible window
        // satisfies the wait below.
        let windowSnapshot = isLauncher ? WineWindowSnapshot.capture() : nil

        // The helper polls for HoYoPlay's window, so start it before the
        // launcher itself. A stale instance was terminated above already.
        if isLauncher {
            timeline.mark("requesting titlebar helper")
        }
        HoYoPlayLaunch.hideNativeTitleBarIfNeeded(for: url, bottle: bottle)
        if isLauncher {
            timeline.mark("titlebar helper requested")
        }

        if isLauncher {
            // Catch games HoYoPlay starts itself and relaunch them through
            // Whisky's patch pipeline instead.
            HoYoPlayLaunch.startGameLaunchInterceptor(bottle: bottle)
        }

        var startStatus: Int32 = 0
        do {
            timeline.mark("Wine launch starting")
            for await output in try Self.runWineProcess(
                name: url.lastPathComponent,
                args: ["start", "/unix", url.path(percentEncoded: false)] + arguments,
                bottle: bottle,
                environment: launchEnvironment,
                executableURL: gameModeLoader
            ) {
                switch output {
                case .started(let process):
                    timeline.mark("wine start process started pid=\(process.processIdentifier)")
                case .terminated(let process):
                    startStatus = process.terminationStatus
                    timeline.mark("wine start process exited status=\(startStatus)")
                default:
                    break
                }
            }
        } catch {
            activeBeacon?.stop()
            timeline.mark("launch error: \(error.localizedDescription)")
            throw error
        }

        if startStatus != 0 {
            activeBeacon?.stop()
        }

        // `wine start` exits before HoYoPlay's CEF window is visible. Keep the
        // launch spinner alive until the launcher actually appears, otherwise
        // the UI looks finished while the window is still missing and the user
        // clicks the pin again.
        if let windowSnapshot, !windowSnapshot.hasVisibleWindow {
            timeline.mark("waiting for launcher window")
            let appeared = await WineWindowSnapshot.waitForNewWindow(
                since: windowSnapshot,
                timeout: 60
            )
            timeline.mark(appeared ? "launcher window visible" : "launcher window wait timed out")
            if !appeared {
                activeBeacon?.stop()
            }
        } else if isLauncher {
            timeline.mark("launcher window already visible")
        }

        if isLauncher {
            HoYoPlayLaunch.startStaleProcessMonitor()
        }
    }

    public static func generateRunCommand(
        at url: URL, bottle: Bottle, args: String, environment: [String: String]
    ) -> String {
        let wineBinary = WineRuntimeManager.wineBinary(bottle: bottle)
        var arguments = args
        if HoYoPlayLaunch.isLauncher(at: url) {
            HoYoPlayLaunch.terminateStaleLauncherProcesses()
        }
        if usesDXMT(bottle: bottle) {
            let existing = arguments.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let extraArguments = HoYoPlayLaunch.additionalArguments(for: url, existing: existing)
            if !extraArguments.isEmpty {
                arguments = ([arguments] + extraArguments).joined(separator: " ")
            }
        }
        var wineCmd = "\(wineBinary.esc) start /unix \(url.esc) \(arguments)"
        var launchEnvironment = environment
        _ = WineDockIcon.prepare(for: bottle, environment: &launchEnvironment)
        let env = constructWineEnvironment(for: bottle, environment: launchEnvironment)
        for environment in env {
            wineCmd = "\(environment.key)=\"\(environment.value)\" " + wineCmd
        }

        if let helper = HoYoPlayLaunch.titleBarHelperURL, HoYoPlayLaunch.isLauncher(at: url) {
            var helperCmd = "\(wineBinary.esc) \(helper.esc)"
            for environment in env {
                helperCmd = "\(environment.key)=\"\(environment.value)\" " + helperCmd
            }
            // The helper waits for HoYoPlay's window, so run it in the
            // background and start the launcher right away.
            wineCmd = "( \(helperCmd) >/dev/null 2>&1 & ) ; " + wineCmd
        }

        return wineCmd
    }

    public static func generateTerminalEnvironmentCommand(bottle: Bottle) -> String {
        let binFolder = WineRuntimeManager.binFolder(bottle: bottle)
        let wineBinaryName = WineRuntimeManager.wineBinary(bottle: bottle).lastPathComponent
        var cmd = """
        export PATH=\"\(binFolder.path):$PATH\"
        export WINE=\"\(wineBinaryName)\"
        alias wine=\"\(wineBinaryName)\"
        alias winecfg=\"\(wineBinaryName) winecfg\"
        alias msiexec=\"\(wineBinaryName) msiexec\"
        alias regedit=\"\(wineBinaryName) regedit\"
        alias regsvr32=\"\(wineBinaryName) regsvr32\"
        alias wineboot=\"\(wineBinaryName) wineboot\"
        alias wineconsole=\"\(wineBinaryName) wineconsole\"
        alias winedbg=\"\(wineBinaryName) winedbg\"
        alias winefile=\"\(wineBinaryName) winefile\"
        alias winepath=\"\(wineBinaryName) winepath\"
        """

        let env = constructWineEnvironment(for: bottle, environment: constructWineEnvironment(for: bottle))
        for environment in env {
            cmd += "\nexport \(environment.key)=\"\(environment.value)\""
        }

        return cmd
    }

    /// Run a `wineserver` command with the given arguments and return the output result
    private static func runWineserver(_ args: [String], bottle: Bottle) async throws -> String {
        var result: [ProcessOutput] = []

        for await output in try Self.runWineserverProcess(args: args, bottle: bottle, environment: [:]) {
            result.append(output)
        }

        return result.compactMap { output -> String? in
            switch output {
            case .started, .terminated:
                return nil
            case .message(let message), .error(let message):
                return message
            }
        }.joined()
    }

    @discardableResult
    /// Run a `wine` command with the given arguments and return the output result
    public static func runWine(
        _ args: [String], bottle: Bottle?, environment: [String: String] = [:], log: Bool = true
    ) async throws -> String {
        var result: [String] = []
        let fileHandle = log ? try makeFileHandle() : nil
        var environment = environment

        if log, Self.currentLogSessionURL == nil {
            fileHandle?.writeApplicaitonInfo()
        }

        if let bottle = bottle {
            // Ensure runtime isolation before any Wine command runs.
            try await WineRuntimeManager.ensureIsolatedRuntime(
                bottle: bottle,
                baseRuntimeId: bottle.settings.wineRuntimeId
            )
            if log, Self.currentLogSessionURL == nil {
                fileHandle?.writeInfo(for: bottle)
            }
            environment = constructWineEnvironment(for: bottle, environment: environment)
        }

        let executableURL: URL = {
            if let bottle {
                return WineRuntimeManager.wineBinary(bottle: bottle)
            }
            return defaultWineBinary
        }()

        for await output in try runWineProcess(
            args: args,
            environment: environment,
            executableURL: executableURL,
            fileHandle: fileHandle
        ) {
            switch output {
            case .started, .terminated:
                break
            case .message(let message), .error(let message):
                result.append(message)
            }
        }

        return result.joined()
    }

    public static func wineVersion() async throws -> String {
        var output = try await runWine(["--version"], bottle: nil)
        output.replace("wine-", with: "")

        // Deal with WineCX version names
        if let index = output.firstIndex(where: { $0.isWhitespace }) {
            return String(output.prefix(upTo: index))
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func wineVersion(bottle: Bottle) async throws -> String {
        var output = try await runWine(["--version"], bottle: bottle)
        output.replace("wine-", with: "")

        // Deal with WineCX version names
        if let index = output.firstIndex(where: { $0.isWhitespace }) {
            return String(output.prefix(upTo: index))
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    public static func runBatchFile(url: URL, bottle: Bottle) async throws -> String {
        return try await runWine(["cmd", "/c", url.path(percentEncoded: false)], bottle: bottle)
    }

    public static func killBottle(bottle: Bottle) throws {
        Task.detached(priority: .userInitiated) {
            await killBottleAndWait(bottle: bottle)
        }
    }

    /// Terminate every process in a bottle and wait (with a bounded timeout)
    /// for `wineserver -k` to finish.
    ///
    /// App termination uses this instead of the old fire-and-forget task. A
    /// detached task was often cancelled when the app exited, leaving HYP/CEF
    /// and wineserver processes behind.
    public static func killBottleAndWait(bottle: Bottle, timeout: TimeInterval = 2.0) async {
        // Stop/cancel an in-flight prewarm before sending -k, so a prewarm
        // cannot start a new persistent server after the kill has finished.
        await clearPrewarmState(bottle: bottle)
        await Task.detached(priority: .userInitiated) {
            killBottleSynchronously(bottle: bottle, timeout: timeout)
        }.value
    }

    /// Wait for the bottle's wineserver to exit unless a HoYoPlay launcher is
    /// still running. The launcher shares the same wineserver; waiting for it
    /// would block game launch until the launcher closes.
    public static func waitForWineserverToExitIfIdle(
        bottle: Bottle, timeout: TimeInterval = 8.0
    ) async {
        // A prewarmed server is intentionally persistent for a bounded time;
        // waiting for it to exit here would add a fixed delay to every launch
        // and post-game cleanup. Shut it down explicitly with -k when needed.
        if await hasPersistentPrewarmServer(bottle: bottle) { return }
        guard !HoYoPlayLaunch.hasLauncherProcesses() else { return }
        await waitForWineserverToExit(bottle: bottle, timeout: timeout)
    }

    /// Wait for the bottle's wineserver to exit before changing runtime or game
    /// files. The wait is bounded so a stuck server cannot block launching.
    public static func waitForWineserverToExit(bottle: Bottle, timeout: TimeInterval = 8.0) async {
        await Task.detached(priority: .utility) {
            waitForWineserverToExitSynchronously(bottle: bottle, timeout: timeout)
        }.value
    }

    private static func waitForWineserverToExitSynchronously(bottle: Bottle, timeout: TimeInterval) {
        let process = Process()
        process.executableURL = WineRuntimeManager.wineserverBinary(bottle: bottle)
        process.arguments = ["-w"]
        process.environment = constructWineServerEnvironment(for: bottle)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            semaphore.signal()
        }

        do {
            try process.run()
        } catch {
            return
        }

        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if semaphore.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
            }
        }
    }

    private static func killBottleSynchronously(bottle: Bottle, timeout: TimeInterval) {
        let process = Process()
        process.executableURL = WineRuntimeManager.wineserverBinary(bottle: bottle)
        process.arguments = ["-k"]
        process.environment = constructWineServerEnvironment(for: bottle)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            semaphore.signal()
        }

        do {
            try process.run()
        } catch {
            return
        }

        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if semaphore.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
            }
        }
    }

    public static func enableDXVK(bottle: Bottle) throws {
        try FileManager.default.replaceDLLs(
            in: bottle.url.appending(path: "drive_c").appending(path: "windows").appending(path: "system32"),
            withContentsIn: Wine.dxvkFolder.appending(path: "x64")
        )
        try FileManager.default.replaceDLLs(
            in: bottle.url.appending(path: "drive_c").appending(path: "windows").appending(path: "syswow64"),
            withContentsIn: Wine.dxvkFolder.appending(path: "x32")
        )
    }

    /// Whether the bottle's runtime uses DXMT for D3D translation.
    private static func usesDXMT(bottle: Bottle) -> Bool {
        let runtimeId = bottle.settings.wineRuntimeId
        // WhiskyWine is the compatibility fallback and is never a DXMT target.
        guard runtimeId != WineRuntimes.whiskyDefaultId else { return false }
        return WineRuntimes.runtime(id: runtimeId)?.renderBackend == .dxmt
    }

    /// Construct an environment merging the bottle values with the given values
    private static func constructWineEnvironment(
        for bottle: Bottle, environment: [String: String] = [:]
    ) -> [String: String] {
        var result: [String: String] = [
            "WINEPREFIX": bottle.url.path,
            "WHISKY_BOTTLE_ID": bottle.url.standardizedFileURL.path,
            "WINEDEBUG": "fixme-all",
            "GST_DEBUG": "1"
        ]
        if bottle.settings.wineRuntimeId != WineRuntimes.whiskyDefaultId,
           let runtime = WineRuntimes.runtime(id: bottle.settings.wineRuntimeId),
           runtime.renderBackend == .dxmt {
            // Keep DXMT logs out of Application Support (and out of the main session log folder).
            // DXMT writes its own log files; we place them under ~/Library/Logs/Whisky/DXMT.
            let dxmtLogsRoot = WhiskyPaths.logsRoot.appending(path: "DXMT", directoryHint: .isDirectory)
            if !FileManager.default.fileExists(atPath: dxmtLogsRoot.path(percentEncoded: false)) {
                try? FileManager.default.createDirectory(at: dxmtLogsRoot, withIntermediateDirectories: true)
            }
            result["DXMT_LOG_PATH"] = dxmtLogsRoot.path(percentEncoded: false)
            // DXMT applies its own D3D11 frame-rate cap. Keep the previous 60
            // default unless the HK4e FPS unlock is enabled, in which case
            // allow the full supported range so changing the target does not
            // require restarting the game.
            let dxmtMaxFrameRate = bottle.settings.gamePreset == .hk4e &&
                bottle.settings.hk4eFPSUnlockEnabled ? 240 : 60
            result["DXMT_CONFIG"] = "d3d11.preferredMaxFrameRate=\(dxmtMaxFrameRate);"
            // Keep DXMT config per-bottle to avoid cross-bottle side effects.
            result["DXMT_CONFIG_FILE"] = bottle.url.appending(path: "dxmt.conf").path(percentEncoded: false)
            // `atdec` (AudioToolbox AAC) only accepts raw AAC with a valid
            // codec_data/magic cookie. Media Foundation sources also deliver
            // ADTS AAC, and `atdec` rejects those caps, leaving the transform
            // with no output forever. Prefer libav's AAC decoder and keep
            // `aacparse` available so ADTS input is converted to raw frames
            // before decoding.
            result["GST_PLUGIN_FEATURE_RANK"] = "atdec:NONE,avdec_h264:MAX,avdec_aac:MAX"
        }
        bottle.settings.environmentVariables(wineEnv: &result)

        // Make the per-runtime GStreamer framework visible to Wine's media
        // stack. The patched winegstreamer.so uses a relative rpath, so this is
        // a fallback for base runtimes and for plugin/scanner discovery.
        let mediaEnvironment = WineGStreamer.environment(
            forRuntimeRoot: WineRuntimeManager.effectiveWineRoot(bottle: bottle)
        )
        for (key, value) in mediaEnvironment {
            if let existing = result[key], !existing.isEmpty {
                if key == "DYLD_FALLBACK_LIBRARY_PATH" {
                    result[key] = value + ":" + existing
                }
            } else {
                result[key] = value
            }
        }

        guard !environment.isEmpty else {
            addIconTemplateLibrary(to: &result, bottle: bottle)
            WineAudioFollow.add(to: &result, bottle: bottle)
            return result
        }
        let mediaFallback = result["DYLD_FALLBACK_LIBRARY_PATH"]
        result.merge(environment, uniquingKeysWith: { $1 })
        if let mediaFallback, !mediaFallback.isEmpty {
            if let launchFallback = result["DYLD_FALLBACK_LIBRARY_PATH"], !launchFallback.isEmpty {
                if launchFallback != mediaFallback {
                    result["DYLD_FALLBACK_LIBRARY_PATH"] = launchFallback + ":" + mediaFallback
                }
            } else {
                result["DYLD_FALLBACK_LIBRARY_PATH"] = mediaFallback
            }
        }
        addIconTemplateLibrary(to: &result, bottle: bottle)
        WineAudioFollow.add(to: &result, bottle: bottle)
        return result
    }

    /// Inject the Dock icon template into Wine's Cocoa processes. Runtimes with
    /// patch `0017` do this inside `winemac.drv`, so they must not load the
    /// compatibility dylib as well.
    private static func addIconTemplateLibrary(to environment: inout [String: String], bottle: Bottle) {
        removeInjectedLibrary("WhiskyIconTemplate.dylib", from: &environment)
        guard !WineDockIcon.supportsNativeDock(for: bottle) else { return }

        let candidates = [
            Bundle.main.bundleURL
                .appending(path: "Contents", directoryHint: .isDirectory)
                .appending(path: "Resources", directoryHint: .isDirectory)
                .appending(path: "WhiskyIconTemplate.dylib"),
            Bundle.main.resourceURL?.appending(path: "WhiskyIconTemplate.dylib")
        ].compactMap { $0 }
        guard let library = candidates.first(where: {
            FileManager.default.fileExists(atPath: $0.path(percentEncoded: false))
        }) else {
            return
        }

        let path = library.path(percentEncoded: false)
        let key = "DYLD_INSERT_LIBRARIES"
        let existing = environment[key] ?? ""
        environment[key] = existing.isEmpty ? path : "\(path):\(existing)"
    }

    private static func removeInjectedLibrary(_ name: String, from environment: inout [String: String]) {
        let key = "DYLD_INSERT_LIBRARIES"
        guard let existing = environment[key] else { return }
        let entries = existing.split(separator: ":").map(String.init).filter {
            ($0 as NSString).lastPathComponent != name
        }
        if entries.isEmpty {
            environment.removeValue(forKey: key)
        } else {
            environment[key] = entries.joined(separator: ":")
        }
    }

    /// Construct an environment merging the bottle values with the given values
    private static func constructWineServerEnvironment(
        for bottle: Bottle, environment: [String: String] = [:]
    ) -> [String: String] {
        var result: [String: String] = [
            "WINEPREFIX": bottle.url.path,
            "WHISKY_BOTTLE_ID": bottle.url.standardizedFileURL.path,
            "WINEDEBUG": "fixme-all",
            "GST_DEBUG": "1"
        ]
        guard !environment.isEmpty else { return result }
        result.merge(environment, uniquingKeysWith: { $1 })
        return result
    }
}

enum WineInterfaceError: Error {
    case invalidResponce
}

enum RegistryType: String {
    case binary = "REG_BINARY"
    case dword = "REG_DWORD"
    case qword = "REG_QWORD"
    case string = "REG_SZ"
}

extension Wine {
    public static let logsFolder = WhiskyPaths.logsRoot
    private static let logAppendLock = NSLock()

    /// Append a small line to the log session shared by this launch.
    ///
    /// Each marker opens and closes the file so it cannot interfere with the
    /// long-lived handles that stream Wine process output.
    public static func appendToCurrentLog(_ line: String) {
        guard let sessionURL = currentLogSessionURL else { return }
        logAppendLock.lock()
        defer { logAppendLock.unlock() }
        do {
            let handle = try openLogFileForAppending(at: sessionURL)
            defer { try? handle.close() }
            try handle.write(contentsOf: Data(line.utf8))
        } catch {
            Logger.wineKit.debug("Could not append launch timing: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Open a log file with `O_APPEND` so timing markers and Wine output from
    /// separate handles cannot overwrite each other.
    private static func openLogFileForAppending(at url: URL) throws -> FileHandle {
        let fd = Darwin.open(url.path(percentEncoded: false), O_WRONLY | O_APPEND)
        guard fd >= 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    public static func withLogSession<T>(for bottle: Bottle?, operation: () async throws -> T) async throws -> T {
        if Self.currentLogSessionURL != nil {
            return try await operation()
        }

        let sessionURL = try createLogSessionURL(bottle: bottle)
        return try await Self.$currentLogSessionURL.withValue(sessionURL) {
            try await operation()
        }
    }

    public static func latestLogFileURL() -> URL? {
        let fm = FileManager.default
        let logsPath = logsFolder.path(percentEncoded: false)
        guard fm.fileExists(atPath: logsPath) else { return nil }
        do {
            let urls = try fm.contentsOfDirectory(at: logsFolder, includingPropertiesForKeys: [.contentModificationDateKey])
                .filter { $0.pathExtension == "log" }
            return urls.sorted {
                let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return d1 < d2
            }.last
        } catch {
            return nil
        }
    }

    public static func makeFileHandle() throws -> FileHandle {
        try ensureLogsFolderExists()

        if let sessionURL = Self.currentLogSessionURL {
            return try openLogFileForAppending(at: sessionURL)
        }

        let fileURL = nextLogFileURL()
        try "".write(to: fileURL, atomically: true, encoding: .utf8)
        return try openLogFileForAppending(at: fileURL)
    }

    private static func createLogSessionURL(bottle: Bottle?) throws -> URL {
        try ensureLogsFolderExists()

        let fileURL = nextLogFileURL()
        try "".write(to: fileURL, atomically: true, encoding: .utf8)
        let fileHandle = try FileHandle(forWritingTo: fileURL)
        fileHandle.writeApplicaitonInfo()
        if let bottle {
            fileHandle.writeInfo(for: bottle)
        }
        try fileHandle.close()
        return fileURL
    }

    private static func nextLogFileURL() -> URL {
        let dateString = Date.now.ISO8601Format()
        return Self.logsFolder.appending(path: dateString).appendingPathExtension("log")
    }

    private static func ensureLogsFolderExists() throws {
        let logsPath = Self.logsFolder.path(percentEncoded: false)
        if !FileManager.default.fileExists(atPath: logsPath) {
            try FileManager.default.createDirectory(at: Self.logsFolder, withIntermediateDirectories: true)
        }
    }
}

extension Wine {
    private enum RegistryKey: String {
        case currentVersion = #"HKLM\Software\Microsoft\Windows NT\CurrentVersion"#
        case macDriver = #"HKCU\Software\Wine\Mac Driver"#
        case desktop = #"HKCU\Control Panel\Desktop"#
    }

    private static func addRegistryKey(
        bottle: Bottle, key: String, name: String, data: String, type: RegistryType
    ) async throws {
        try await runWine(
            ["reg", "add", key, "-v", name, "-t", type.rawValue, "-d", data, "-f"],
            bottle: bottle
        )
    }

    private static func queryRegistryKey(
        bottle: Bottle, key: String, name: String, type: RegistryType
    ) async throws -> String? {
        let output = try await runWine(["reg", "query", key, "-v", name], bottle: bottle, log: false)
        if output.contains("Unable to find the specified registry value") ||
            output.contains("Unable to access or create the specified registry key") ||
            output.contains("Invalid system key") {
            return nil
        }
        let lines = output.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline)

        guard let line = lines.first(where: { $0.contains(type.rawValue) }) else { return nil }
        let array = line.split(omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
        guard let value = array.last else { return nil }
        return String(value)
    }

    public static func changeBuildVersion(bottle: Bottle, version: Int) async throws {
        try await addRegistryKey(bottle: bottle, key: RegistryKey.currentVersion.rawValue,
                                name: "CurrentBuild", data: "\(version)", type: .string)
        try await addRegistryKey(bottle: bottle, key: RegistryKey.currentVersion.rawValue,
                                name: "CurrentBuildNumber", data: "\(version)", type: .string)
    }

    public static func winVersion(bottle: Bottle) async throws -> WinVersion {
        let output = try await Wine.runWine(["winecfg", "-v"], bottle: bottle)
        let lines = output.split(whereSeparator: \.isNewline)

        if let lastLine = lines.last {
            let winString = String(lastLine)

            if let version = WinVersion(rawValue: winString) {
                return version
            }
        }

        throw WineInterfaceError.invalidResponce
    }

    public static func buildVersion(bottle: Bottle) async throws -> String? {
        return try await Wine.queryRegistryKey(
            bottle: bottle, key: RegistryKey.currentVersion.rawValue,
            name: "CurrentBuild", type: .string
        )
    }

    public static func retinaMode(bottle: Bottle) async throws -> Bool {
        let values: Set<String> = ["y", "n"]
        guard let output = try await Wine.queryRegistryKey(
            bottle: bottle, key: RegistryKey.macDriver.rawValue, name: "RetinaMode", type: .string
        ), values.contains(output) else {
            try await changeRetinaMode(bottle: bottle, retinaMode: false)
            return false
        }
        return output == "y"
    }

    public static func changeRetinaMode(bottle: Bottle, retinaMode: Bool) async throws {
        try await Wine.addRegistryKey(
            bottle: bottle, key: RegistryKey.macDriver.rawValue, name: "RetinaMode", data: retinaMode ? "y" : "n",
            type: .string
        )
    }

    public static func dpiResolution(bottle: Bottle) async throws -> Int? {
        guard let output = try await Wine.queryRegistryKey(bottle: bottle, key: RegistryKey.desktop.rawValue,
                                                     name: "LogPixels", type: .dword
        ) else { return nil }

        let noPrefix = output.replacingOccurrences(of: "0x", with: "")
        let int = Int(noPrefix, radix: 16)
        guard let int = int else { return nil }
        return int
    }

    public static func changeDpiResolution(bottle: Bottle, dpi: Int) async throws {
        try await Wine.addRegistryKey(
            bottle: bottle, key: RegistryKey.desktop.rawValue, name: "LogPixels", data: String(dpi),
            type: .dword
        )
    }

    @discardableResult
    public static func control(bottle: Bottle) async throws -> String {
        return try await Wine.runWine(["control"], bottle: bottle)
    }

    @discardableResult
    public static func regedit(bottle: Bottle) async throws -> String {
        let fileHandle = try makeFileHandle()
        if Self.currentLogSessionURL == nil {
            fileHandle.writeApplicaitonInfo()
            fileHandle.writeInfo(for: bottle)
        }

        let regeditBinary = WineRuntimeManager.binFolder(bottle: bottle).appending(path: "regedit")
        let executableURL = FileManager.default.fileExists(atPath: regeditBinary.path(percentEncoded: false))
            ? regeditBinary
            : WineRuntimeManager.wineBinary(bottle: bottle)
        let args: [String] = executableURL == regeditBinary ? [] : ["regedit"]

        var result: [String] = []
        for await output in try runProcess(
            name: "regedit",
            args: args,
            environment: constructWineEnvironment(for: bottle),
            executableURL: executableURL,
            fileHandle: fileHandle
        ) {
            switch output {
            case .started, .terminated:
                break
            case .message(let message), .error(let message):
                result.append(message)
            }
        }
        return result.joined()
    }

    @discardableResult
    public static func cfg(bottle: Bottle) async throws -> String {
        return try await Wine.runWine(["winecfg"], bottle: bottle)
    }

    @discardableResult
    public static func taskManager(bottle: Bottle) async throws -> String {
        return try await Wine.runWine(["taskmgr"], bottle: bottle)
    }

    @discardableResult
    public static func changeWinVersion(bottle: Bottle, win: WinVersion) async throws -> String {
        return try await Wine.runWine(["winecfg", "-v", win.rawValue], bottle: bottle)
    }
}
