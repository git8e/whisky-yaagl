//
//  NAPPatch.swift
//  WhiskyKit
//

import Foundation

public enum NAPPatch {
    private static var fm: FileManager { FileManager.default }
    private static let launchFixBlockNetworkSeconds: UInt64 = 10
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
        let dir = bottle.url.appendingPathComponent("NAP", isDirectory: true)
        if !fm.fileExists(atPath: dir.path(percentEncoded: false)) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func patchRemovedFiles(gameDir: URL, removed: [String]) {
        for rel in removed {
            let src = gameDir.appendingPathComponent(rel, isDirectory: false)
            let bak = gameDir.appendingPathComponent(rel + ".bak", isDirectory: false)
            guard fm.fileExists(atPath: src.path(percentEncoded: false)) else { continue }
            if fm.fileExists(atPath: bak.path(percentEncoded: false)) { continue }
            try? fm.createDirectory(at: bak.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.moveItem(at: src, to: bak)
        }
    }

    private static func revertRemovedFiles(gameDir: URL, removed: [String]) {
        for rel in removed {
            let src = gameDir.appendingPathComponent(rel, isDirectory: false)
            let bak = gameDir.appendingPathComponent(rel + ".bak", isDirectory: false)
            guard fm.fileExists(atPath: bak.path(percentEncoded: false)) else { continue }
            if fm.fileExists(atPath: src.path(percentEncoded: false)) {
                try? fm.removeItem(at: src)
            }
            try? fm.moveItem(at: bak, to: src)
        }
    }

    public static func applyAndRun(
        program: Program,
        args: [String],
        environment: [String: String],
        timeline: LaunchTimeline? = nil,
        beacon: WineLaunchBundle? = nil
    ) async throws {
        let bottle = program.bottle
        timeline?.mark("waiting for prewarm")
        await Wine.waitForPrewarm(bottle: bottle)
        timeline?.mark("prewarm ready; waiting for wineserver")
        await Wine.waitForWineserverToExitIfIdle(bottle: bottle)
        timeline?.mark("runtime preparation starting")
        try await WineRuntimeManager.ensureIsolatedRuntime(bottle: bottle, baseRuntimeId: bottle.settings.wineRuntimeId)
        timeline?.mark("isolated runtime ready")
        let exeURL = program.url
        let gameDir = exeURL.deletingLastPathComponent()
        let region = bottle.settings.napRegion

        let runtime = WineRuntimes.runtime(id: bottle.settings.wineRuntimeId)
        let usesDXMT = (runtime?.renderBackend == .dxmt)
        // Bundled-DXMT runtimes need no injection and skip the macdrv preflight.
        let injectsDXMT = usesDXMT && HK4eDXMT.needsInjection(runtime: runtime)

        if injectsDXMT,
           !WineRuntimeManager.supportsDXMT(
               runtimeRoot: WineRuntimeManager.effectiveWineRoot(bottle: bottle)
           ) {
            throw WineRuntimeManagerError.dxmtUnsupported(bottle.settings.wineRuntimeId)
        }

        let removedFiles = NapGame.removedFiles(executableURL: exeURL)
        patchRemovedFiles(gameDir: gameDir, removed: removedFiles)
        defer { revertRemovedFiles(gameDir: gameDir, removed: removedFiles) }

        if bottle.settings.napFixWebview {
            await NapWebviewFix.applyIfNeeded(bottle: bottle, region: region)
        }

        if injectsDXMT {
            try? await NAPDXMT.ensureInstalled(runtime: runtime)
            NAPDXMT.applyToRuntime(
                runtimeRoot: WineRuntimeManager.effectiveWineRoot(bottle: bottle),
                runtime: runtime
            )
            try? NAPDXMT.applyToPrefix(prefixURL: bottle.url, runtime: runtime)
        }

        var mergedEnv = environment
        if usesDXMT && NAPDXMT.useNativeDlls() {
            mergedEnv["WINEDLLOVERRIDES"] = "d3d11,dxgi=n,b"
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

        var resolutionArgs: [String] = []
        if bottle.settings.napCustomResolutionEnabled,
           bottle.settings.napCustomResolutionWidth > 0,
           bottle.settings.napCustomResolutionHeight > 0 {
            resolutionArgs = [
                "-screen-width",
                String(bottle.settings.napCustomResolutionWidth),
                "-screen-height",
                String(bottle.settings.napCustomResolutionHeight),
                "-screen-fullscreen",
                "0"
            ]
        }

        let work = try workDir(bottle: bottle)
        let batURL = work.appending(path: "nap_run.bat", directoryHint: .notDirectory)
        defer { try? fm.removeItem(at: batURL) }
        let exeWine = toWinePath(exeURL.path(percentEncoded: false))
        let dirWine = toWinePath(gameDir.path(percentEncoded: false))
        let hkProtectWine = toWinePath(
            gameDir.appendingPathComponent("HoYoKProtect.sys", isDirectory: false).path(percentEncoded: false)
        )
        let joinedArgs = (resolutionArgs + args).map(quoteForBatch).joined(separator: " ")

        let bat = """
        @echo off
        cd "%~dp0"
        if exist \(quoteForBatch(hkProtectWine)) copy /y \(quoteForBatch(hkProtectWine)) "%WINDIR%\\system32\\" >nul
        cd /d "\(dirWine)"
        \(quoteForBatch(exeWine)) \(joinedArgs)
        """
        try bat.write(to: batURL, atomically: true, encoding: .utf8)
        let batWine = toWinePath(batURL.path(percentEncoded: false))
        timeline?.mark("launch batch ready")

        var exitCode: Int32 = 0
        do {
            if bottle.settings.napLaunchFixBlockNetwork {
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
            if bottle.settings.napCustomResolutionEnabled {
                await NapResolution.revertIfNeeded(bottle: bottle, region: region)
            }
            throw error
        }

        timeline?.mark("waiting for post-launch wineserver idle")
        await Wine.waitForWineserverToExitIfIdle(bottle: bottle)
        timeline?.mark("post-launch wineserver idle")
        if bottle.settings.napCustomResolutionEnabled {
            await NapResolution.revertIfNeeded(bottle: bottle, region: region)
        }

        if exitCode != 0 {
            beacon?.stop()
            throw NAPPatchError.gameExited(code: Int(exitCode))
        }
    }
}

public enum NAPPatchError: LocalizedError {
    case gameExited(code: Int)

    public var errorDescription: String? {
        switch self {
        case .gameExited(let code):
            return String(format: String(localized: "error.gameProcessExitedWithCode"), code)
        }
    }
}
