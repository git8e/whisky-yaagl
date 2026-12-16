//
//  HKRPGPatch.swift
//  WhiskyKit
//

import Foundation

public enum HKRPGPatch {
    private static var fm: FileManager { FileManager.default }
    private static let launchFixBlockNetworkSeconds: UInt64 = 15
    private static let launchFixProxyHost = "127.0.0.1"
    private static let launchFixProxyPort = "1"

    private static func toWinePath(_ absPath: String) -> String {
        "Z:" + absPath.replacingOccurrences(of: "/", with: "\\")
    }

    private static func quoteForBatch(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    private static func workDir(bottle: Bottle) throws -> URL {
        let dir = bottle.url.appendingPathComponent("HKRPG", isDirectory: true)
        if !fm.fileExists(atPath: dir.path(percentEncoded: false)) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func stateURL(bottle: Bottle) throws -> URL {
        try workDir(bottle: bottle).appending(path: "patch-state.json")
    }

    private static func loadState(bottle: Bottle) -> HKRPGPatchState? {
        do {
            let url = try stateURL(bottle: bottle)
            guard fm.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(HKRPGPatchState.self, from: data)
        } catch {
            return nil
        }
    }

    private static func saveState(bottle: Bottle, state: HKRPGPatchState) {
        do {
            let url = try stateURL(bottle: bottle)
            let data = try JSONEncoder().encode(state)
            try data.write(to: url)
        } catch {
            // ignore
        }
    }

    private static func clearState(bottle: Bottle) {
        do {
            let url = try stateURL(bottle: bottle)
            if fm.fileExists(atPath: url.path(percentEncoded: false)) {
                try? fm.removeItem(at: url)
            }
        } catch {
            // ignore
        }
    }

    private static func patchRemovedFiles(gameDir: URL, removed: [String]) {
        for rel in removed {
            let url = gameDir.appendingPathComponent(rel, isDirectory: false)
            let bak = URL(fileURLWithPath: url.path(percentEncoded: false) + ".bak")
            guard fm.fileExists(atPath: url.path(percentEncoded: false)) else { continue }
            if !fm.fileExists(atPath: bak.path(percentEncoded: false)) {
                try? fm.moveItem(at: url, to: bak)
            }
        }
    }

    private static func revertRemovedFiles(gameDir: URL, removed: [String]) {
        for rel in removed {
            let url = gameDir.appendingPathComponent(rel, isDirectory: false)
            let bak = URL(fileURLWithPath: url.path(percentEncoded: false) + ".bak")
            guard fm.fileExists(atPath: bak.path(percentEncoded: false)) else { continue }
            if fm.fileExists(atPath: url.path(percentEncoded: false)) {
                try? fm.removeItem(at: url)
            }
            try? fm.moveItem(at: bak, to: url)
        }
    }

    public static func revertIfNeeded(bottle: Bottle, prefixURL: URL) async {
        guard let state = loadState(bottle: bottle), state.patched else { return }

        let gameDir = URL(fileURLWithPath: state.gameDir, isDirectory: true)
        if state.removedFiles {
            revertRemovedFiles(gameDir: gameDir, removed: HKRPGGame.removedFiles())
        }

        clearState(bottle: bottle)
    }

    private static func postRevert(bottle: Bottle, gameDir: URL, prefixURL: URL, state: HKRPGPatchState) async {
        if state.removedFiles {
            revertRemovedFiles(gameDir: gameDir, removed: HKRPGGame.removedFiles())
        }
        clearState(bottle: bottle)
    }

    public static func applyAndRun(
        program: Program,
        args: [String],
        environment: [String: String],
        timeline: LaunchTimeline? = nil,
        beacon: WineLaunchBundle? = nil
    ) async throws {
        let bottle = program.bottle
        let prefixURL = bottle.url
        let exeURL = program.url
        let gameDir = exeURL.deletingLastPathComponent()

        timeline?.mark("waiting for prewarm")
        await Wine.waitForPrewarm(bottle: bottle)
        timeline?.mark("prewarm ready; waiting for wineserver")
        await Wine.waitForWineserverToExitIfIdle(bottle: bottle)
        timeline?.mark("wineserver check complete")

        let runtimeId = bottle.settings.wineRuntimeId
        let runtime = WineRuntimes.runtime(id: runtimeId)
        let usesDXMT = (runtime?.renderBackend == .dxmt)
        // Runtimes that ship their own matched DXMT (e.g. 3Shain 9.9) need no
        // injection and must not be rejected by the macdrv preflight.
        let injectsDXMT = usesDXMT && HK4eDXMT.needsInjection(runtime: runtime)
        let supportsPatching = (runtime != nil) && (runtimeId != WineRuntimes.whiskyDefaultId)

        try await WineRuntimeManager.ensureIsolatedRuntime(bottle: bottle, baseRuntimeId: runtimeId)

        if injectsDXMT,
           !WineRuntimeManager.supportsDXMT(
               runtimeRoot: WineRuntimeManager.effectiveWineRoot(bottle: bottle)
           ) {
            throw WineRuntimeManagerError.dxmtUnsupported(runtimeId)
        }

        await revertIfNeeded(bottle: bottle, prefixURL: prefixURL)

        if bottle.settings.hkrpgFixWebview {
            await HKRPGWebviewFix.applyIfNeeded(bottle: bottle, region: bottle.settings.hkrpgRegion)
        }
        if usesDXMT {
            // Mirrors YAAGL: set NV extension when using DXMT.
            try? await HKRPGTweaks.applyNVExtension(bottle: bottle)

            if injectsDXMT {
                // Ensure the runtime-matched DXMT package is present and applied.
                try? await HKRPGDXMT.ensureInstalled(runtime: runtime)
                HKRPGDXMT.applyToRuntime(
                    runtimeRoot: WineRuntimeManager.effectiveWineRoot(bottle: bottle),
                    runtime: runtime
                )
                try? HKRPGDXMT.applyToPrefix(prefixURL: prefixURL, runtime: runtime)
            }
        }

        let state: HKRPGPatchState?
        if supportsPatching, bottle.settings.hkrpgLaunchPatchingEnabled {
            patchRemovedFiles(gameDir: gameDir, removed: HKRPGGame.removedFiles())
            let s = HKRPGPatchState(
                patched: true,
                gameDir: gameDir.path(percentEncoded: false),
                executablePath: exeURL.path(percentEncoded: false),
                removedFiles: true
            )
            saveState(bottle: bottle, state: s)
            state = s
        } else {
            state = nil
        }

        var mergedEnv = environment
        if usesDXMT {
            // Match YAAGL's HKRPG DXMT environment defaults.
            mergedEnv["DXMT_CONFIG"] = "d3d11.preferredMaxFrameRate=60;dxgi.customVendorId=10de;dxgi.customDeviceId=2684"
            mergedEnv["DXMT_ENABLE_NVEXT"] = "1"
            if HKRPGDXMT.useNativeDlls() {
                mergedEnv["WINEDLLOVERRIDES"] = "d3d11,dxgi=n,b"
            }
        }
        let gameModeLoader = WineGameMode.prepare(
            for: program,
            bottle: bottle,
            environment: &mergedEnv
        )
        _ = WineDockIcon.prepare(
            for: bottle,
            gameModeLoader: gameModeLoader,
            displayName: program.launchDisplayName,
            environment: &mergedEnv
        )
        timeline?.mark("Game Mode bundle ready")

        // Ensure Jadeite is installed into the prefix.
        try await HKRPGJadeite.ensureInstalled(bottle: bottle)
        timeline?.mark("Jadeite ready")

        let work = try workDir(bottle: bottle)
        let batURL = work.appending(path: "hkrpg_run.bat", directoryHint: .notDirectory)
        let dirWine = toWinePath(gameDir.path(percentEncoded: false))
        let exeWine = toWinePath(exeURL.path(percentEncoded: false))

        let forwardedArgs = args.map(quoteForBatch).joined(separator: " ")
        let jadeite = #"C:\jadeite\jadeite.exe"#
        let extra = forwardedArgs.isEmpty ? "" : " \(forwardedArgs)"
        let bat = """
        @echo off
        cd "%~dp0"
        cd /d \"\(dirWine)\"
        \(jadeite) \(quoteForBatch(exeWine)) -- -disable-gpu-skinning\(extra)
        """
        try bat.write(to: batURL, atomically: true, encoding: .utf8)
        let batWine = toWinePath(batURL.path(percentEncoded: false))
        timeline?.mark("launch batch ready")

        var exitCode: Int32 = 0
        do {
            if bottle.settings.hkrpgLaunchFixBlockNetwork {
                let host = bottle.settings.proxyHost.trimmingCharacters(in: .whitespacesAndNewlines)
                let port = bottle.settings.proxyPort.trimmingCharacters(in: .whitespacesAndNewlines)
                let server = port.isEmpty ? host : "\(host):\(port)"
                let existingProxyEnabled = bottle.settings.proxyEnabled && !server.isEmpty

                if !existingProxyEnabled {
                    try? await WineProxySettings.applyTemporaryOverride(
                        bottle: bottle,
                        enabled: true,
                        host: launchFixProxyHost,
                        port: launchFixProxyPort
                    )
                    Task.detached(priority: .utility) {
                        try? await Task.sleep(nanoseconds: launchFixBlockNetworkSeconds * 1_000_000_000)
                        try? await WineProxySettings.restoreDesiredState(bottle: bottle)
                    }
                }
            }

            timeline?.mark("Wine launch starting")
            for await output in try Wine.runWineProcess(
                name: exeURL.lastPathComponent,
                args: ["cmd", "/c", batWine],
                bottle: bottle,
                environment: mergedEnv,
                directory: work,
                executableURL: gameModeLoader
            ) {
                switch output {
                case .started(let process):
                    beacon?.setProcessID(process.processIdentifier)
                    timeline?.mark("Wine process started pid=\(process.processIdentifier)")
                case .terminated(let p):
                    exitCode = p.terminationStatus
                    timeline?.mark("Wine process exited status=\(exitCode)")
                    if exitCode != 0 {
                        beacon?.stop()
                    }
                default:
                    break
                }
            }
        } catch {
            beacon?.stop()
            timeline?.mark("launch error: \(error.localizedDescription)")
            await Wine.waitForWineserverToExitIfIdle(bottle: bottle)
            if let state {
                await postRevert(bottle: bottle, gameDir: gameDir, prefixURL: prefixURL, state: state)
            }
            throw error
        }

        timeline?.mark("waiting for post-launch wineserver idle")
        await Wine.waitForWineserverToExitIfIdle(bottle: bottle)
        timeline?.mark("post-launch wineserver idle")
        if let state {
            await postRevert(bottle: bottle, gameDir: gameDir, prefixURL: prefixURL, state: state)
        }
        try? fm.removeItem(at: batURL)

        if exitCode != 0 {
            beacon?.stop()
            throw HKRPGPatchError.gameExited(code: Int(exitCode))
        }
    }
}

public enum HKRPGPatchError: LocalizedError {
    case gameExited(code: Int)

    public var errorDescription: String? {
        switch self {
        case .gameExited(let code):
            return String(format: String(localized: "error.gameExitedWithCode"), code)
        }
    }
}
