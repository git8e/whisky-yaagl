//
//  HKRPGDXMT.swift
//  WhiskyKit
//

import Foundation

/// HSR's DXMT injection front-end. The actual package is selected and installed
/// by `HK4eDXMT`, so HSR/ZZZ and Genshin always agree on the Wine <-> DXMT
/// pairing (upstream 0.74 for signed runtimes, YAAGL 654f547 for YAAGL-patched
/// runtimes, bundled for runtimes that ship their own).
public enum HKRPGDXMT {
    private static var fm: FileManager { FileManager.default }

    public static let dxmtFiles = [
        "d3d10core.dll",
        "d3d11.dll",
        "dxgi.dll",
        "winemetal.dll",
        "winemetal.so",
        "nvngx.dll"
    ]

    public static func installedVersion() -> String? {
        HK4eDXMT.installedVersion()
    }

    public static func useNativeDlls() -> Bool {
        // DXMT is patched into the runtime builtin directory (YAAGL-style).
        return true
    }

    public static func ensureInstalled(
        runtime: WineRuntime?,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws {
        try await HK4eDXMT.ensureInstalled(runtime: runtime, progress: progress)
    }

    private static func sourceDirectory(for runtime: WineRuntime?) -> URL? {
        HK4eDXMT.installDirectory(for: runtime)
    }

    public static func applyToPrefix(prefixURL: URL, runtime: WineRuntime?) throws {
        guard let sourceDir = sourceDirectory(for: runtime) else { return }
        let system32 = prefixURL.appendingPathComponent("drive_c/windows/system32", isDirectory: true)
        guard fm.fileExists(atPath: system32.path(percentEncoded: false)) else { return }

        // Drop any legacy per-prefix D3D DLL copies; DXMT now lives in the
        // runtime builtin directory and only winemetal.dll is needed here.
        restoreBackups(in: system32, names: ["d3d10core.dll", "d3d11.dll", "dxgi.dll"])

        for name in ["winemetal.dll"] {
            let src = sourceDir.appending(path: name)
            let dst = system32.appending(path: name)
            let bak = system32.appending(path: name + ".bak")
            guard fm.fileExists(atPath: src.path(percentEncoded: false)) else { continue }

            if fm.fileExists(atPath: dst.path(percentEncoded: false)), !fm.fileExists(atPath: bak.path(percentEncoded: false)) {
                try? fm.moveItem(at: dst, to: bak)
            }
            if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
                try? fm.removeItem(at: dst)
            }
            try? FileCopy.copyItem(at: src, to: dst, replacing: true)
        }
    }

    private static func restoreBackups(in system32: URL, names: [String]) {
        for name in names {
            let dst = system32.appending(path: name)
            let bak = system32.appending(path: name + ".bak")
            guard fm.fileExists(atPath: bak.path(percentEncoded: false)) else { continue }
            if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
                try? fm.removeItem(at: dst)
            }
            try? fm.moveItem(at: bak, to: dst)
        }
    }

    public static func applyToRuntime(runtimeRoot: URL, runtime: WineRuntime?) {
        guard let sourceDir = sourceDirectory(for: runtime) else { return }
        let builtinDir = runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows", isDirectory: true)

        if fm.fileExists(atPath: builtinDir.path(percentEncoded: false)) {
            for name in ["d3d10core.dll", "d3d11.dll", "dxgi.dll", "nvngx.dll"] {
                copyWithBackup(src: sourceDir.appending(path: name), dst: builtinDir.appending(path: name))
            }
        }

        let winemetalDLLDst = runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows/winemetal.dll", isDirectory: false)
        let winemetalSODst = runtimeRoot.appendingPathComponent("lib/wine/x86_64-unix/winemetal.so", isDirectory: false)

        copyWithBackup(src: sourceDir.appending(path: "winemetal.dll"), dst: winemetalDLLDst)
        copyWithBackup(src: sourceDir.appending(path: "winemetal.so"), dst: winemetalSODst)
    }

    public static func revertRuntime(runtimeRoot: URL) {
        let targets = [
            runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows/d3d10core.dll", isDirectory: false),
            runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows/d3d11.dll", isDirectory: false),
            runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows/dxgi.dll", isDirectory: false),
            runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows/nvngx.dll", isDirectory: false),
            runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows/winemetal.dll", isDirectory: false),
            runtimeRoot.appendingPathComponent("lib/wine/x86_64-unix/winemetal.so", isDirectory: false)
        ]
        for dst in targets {
            let bak = URL(fileURLWithPath: dst.path(percentEncoded: false) + ".bak")
            guard fm.fileExists(atPath: bak.path(percentEncoded: false)) else { continue }
            if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
                try? fm.removeItem(at: dst)
            }
            try? fm.moveItem(at: bak, to: dst)
        }
    }

    public static func revertPrefix(prefixURL: URL) {
        let system32 = prefixURL.appendingPathComponent("drive_c/windows/system32", isDirectory: true)
        guard fm.fileExists(atPath: system32.path(percentEncoded: false)) else { return }
        for name in ["d3d10core.dll", "d3d11.dll", "dxgi.dll", "winemetal.dll"] {
            let dst = system32.appending(path: name)
            let bak = system32.appending(path: name + ".bak")
            guard fm.fileExists(atPath: bak.path(percentEncoded: false)) else { continue }
            if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
                try? fm.removeItem(at: dst)
            }
            try? fm.moveItem(at: bak, to: dst)
        }
    }

    private static func copyWithBackup(src: URL, dst: URL) {
        guard fm.fileExists(atPath: src.path(percentEncoded: false)) else { return }
        guard fm.fileExists(atPath: dst.deletingLastPathComponent().path(percentEncoded: false)) else { return }

        let bak = URL(fileURLWithPath: dst.path(percentEncoded: false) + ".bak")
        if fm.fileExists(atPath: dst.path(percentEncoded: false)), !fm.fileExists(atPath: bak.path(percentEncoded: false)) {
            try? fm.moveItem(at: dst, to: bak)
        }
        if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
            try? fm.removeItem(at: dst)
        }
        try? FileCopy.copyItem(at: src, to: dst, replacing: true)
    }
}
