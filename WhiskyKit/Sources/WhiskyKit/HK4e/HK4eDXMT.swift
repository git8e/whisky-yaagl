//
//  HK4eDXMT.swift
//  WhiskyKit
//

import CryptoKit
import Foundation

public enum HK4eDXMTError: LocalizedError {
    case checksumMismatch
    case packageLayoutUnrecognized
    case unsupportedRuntime(String)

    public var errorDescription: String? {
        switch self {
        case .checksumMismatch:
            return "DXMT 安装包校验失败（SHA-256 不匹配）。"
        case .packageLayoutUnrecognized:
            return "无法识别 DXMT 安装包结构。"
        case .unsupportedRuntime(let id):
            return "运行时 \(id) 没有可用的 DXMT 构建，已跳过注入。"
        }
    }
}

/// Installs and injects the DXMT build that matches a given Wine runtime.
///
/// DXMT is not a single package that works with every Wine build. Two facts
/// drive the pairing:
///
/// 1. Each DXMT build is internally consistent: the PE-side D3D DLLs and the
///    unix-side `winemetal.so` must come from the same build.
/// 2. DXMT needs the `macdrv_functions` table exported by `winemac.so`. Wine
///    builds that hide it (for example the unsigned Gcenx builds) cannot run
///    DXMT at all, regardless of the DXMT version.
///
/// Whisky therefore keeps one package per pairing and only injects when the
/// runtime explicitly advertises the matching `dxmtBuild`.
public enum HK4eDXMT {
    private static var fm: FileManager { FileManager.default }

    /// A reproducible DXMT build that can be injected into a runtime.
    public enum Package: String, Sendable, CaseIterable {
        /// Upstream DXMT 0.74 (dawn-signed builtin). Verified against the
        /// dawn-winery signed runtimes, notably Wine 11.4.
        case upstream074 = "upstream-0.74"
        /// Upstream DXMT 0.80 (dawn-signed builtin). Pairs with Wine 11.8,
        /// which bundles the matching 0.80 unix runtime.
        case upstream080 = "upstream-0.80"
        /// YAAGL's pinned DXMT commit, paired with YAAGL-patched Wine builds.
        case yaagl654f547 = "yaagl-654f547"

        public var version: String {
            switch self {
            case .upstream074:
                return "0.74.0"
            case .upstream080:
                return "0.80.0"
            case .yaagl654f547:
                return "654f547"
            }
        }

        fileprivate var directoryName: String { rawValue }

        fileprivate var archiveName: String {
            switch self {
            case .upstream074:
                return "dxmt-v0.74-builtin-signed.tar.xz"
            case .upstream080:
                return "dxmt-v0.80-builtin-signed.tar.xz"
            case .yaagl654f547:
                return "dxmt-654f547ffab4e0c395ee368aad52bb4586b04576.zip"
            }
        }

        fileprivate var archiveURL: URL {
            switch self {
            case .upstream074:
                return URL(
                    string: "https://github.com/dawn-winery/dawn-signed/releases/download/"
                        + "dxmt-v0.74-builtin-signed/dxmt-v0.74-builtin-signed.tar.xz"
                )!
            case .upstream080:
                return URL(
                    string: "https://github.com/dawn-winery/dawn-signed/releases/download/"
                        + "dxmt-v0.80-builtin-signed/dxmt-v0.80-builtin-signed.tar.xz"
                )!
            case .yaagl654f547:
                return URL(
                    string: "https://github.com/yaagl/anime-game-wine/releases/download/"
                        + "dxmt-654f547/dxmt-654f547ffab4e0c395ee368aad52bb4586b04576.zip"
                )!
            }
        }

        fileprivate var archiveSHA256: String? {
            switch self {
            case .upstream074:
                return "d31a3308a043c24c26fab3b55306d32d3b5c0bd2a5cd000f3be73d42454d3b55"
            case .upstream080:
                return "ba6ea6b58fbdbc1b0175094e6460614e474db40f36465a560dd7f8d578606beb"
            case .yaagl654f547:
                return "fbc0721fb72ebafd2bad0dbdd3d13a52056fd10c4a9a699cee2689363823255b"
            }
        }
    }

    static let yaaglCommit = "654f547ffab4e0c395ee368aad52bb4586b04576"

    /// Kept for callers that display the YAAGL-pinned DXMT version.
    public static var currentDXMTVersion: String { Package.yaagl654f547.version }

    public static let dxmtFiles = [
        "d3d10core.dll",
        "d3d11.dll",
        "dxgi.dll",
        "winemetal.dll",
        "winemetal.so",
        "nvngx.dll"
    ]

    private static let windowsFiles = [
        "d3d10core.dll",
        "d3d11.dll",
        "dxgi.dll",
        "winemetal.dll",
        "nvngx.dll"
    ]

    // MARK: - Runtime pairing

    /// The package that should be injected for `runtime`, or `nil` when the
    /// runtime bundles its own DXMT or is not DXMT-capable.
    public static func package(for runtime: WineRuntime?) -> Package? {
        guard let runtime, runtime.renderBackend == .dxmt else { return nil }
        guard runtime.id != WineRuntimes.whiskyDefaultId else { return nil }
        if runtime.bundledDXMT == true { return nil }

        switch runtime.resolvedDXMTBuild {
        case .some(.bundled):
            return nil
        case .some(.upstream074):
            return .upstream074
        case .some(.upstream080):
            return .upstream080
        case .some(.yaagl654f547):
            return .yaagl654f547
        case .none:
            // Manifests written before `dxmtBuild` existed: infer the pairing
            // from the track/version. Callers must still gate on
            // `WineRuntimeManager.supportsDXMT`.
            if runtime.track.hasPrefix("yaagl") {
                return .yaagl654f547
            }
            if runtime.version.hasPrefix("11.8") {
                return .upstream080
            }
            return .upstream074
        }
    }

    /// Whether this runtime needs Whisky's standalone DXMT package (as opposed
    /// to bundling its own). This deliberately does not probe `winemac.so`:
    /// callers use `WineRuntimeManager.supportsDXMT` to reject runtimes that
    /// cannot run DXMT at all, so the failure is surfaced instead of silently
    /// falling back to wined3d.
    public static func needsInjection(runtime: WineRuntime?) -> Bool {
        guard let runtime, package(for: runtime) != nil else { return false }
        return runtime.id != WineRuntimes.whiskyDefaultId
    }

    public static func installDirectory(for runtime: WineRuntime?) -> URL? {
        guard let package = package(for: runtime) else { return nil }
        return installDirectory(for: package)
    }

    private static func installDirectory(for package: Package) -> URL {
        HK4eResources.dxmtDir.appending(path: package.directoryName, directoryHint: .isDirectory)
    }

    /// Compatibility accessor: the version installed for the YAAGL package, or
    /// the upstream one when only that is present.
    public static func installedVersion() -> String? {
        installedVersion(in: installDirectory(for: .yaagl654f547))
            ?? installedVersion(in: installDirectory(for: .upstream074))
    }

    private static func installedVersion(in dir: URL) -> String? {
        let url = dir.appending(path: "installed-version.txt")
        do {
            guard fm.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
            return try String(contentsOf: url, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
    }

    private static func isInstalledFilesPresent(in dir: URL) -> Bool {
        dxmtFiles.allSatisfy { name in
            fm.fileExists(atPath: dir.appending(path: name).path(percentEncoded: false))
        }
    }

    public static func useNativeDlls() -> Bool {
        // DXMT is patched into the runtime builtin directory (YAAGL-style), so
        // Wine resolves it by default; no native override is required.
        return true
    }

    // MARK: - Installation

    public static func ensureInstalled(
        runtime: WineRuntime?,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws {
        guard let package = package(for: runtime) else {
            throw HK4eDXMTError.unsupportedRuntime(runtime?.id ?? "unknown")
        }
        try await ensureInstalled(package: package, progress: progress)
    }

    /// Legacy entry point. New callers should pass the runtime so the correct
    /// package is selected.
    public static func ensureInstalled(progress: (@Sendable (Double) -> Void)? = nil) async throws {
        try await ensureInstalled(package: .upstream074, progress: progress)
    }

    private static func ensureInstalled(
        package: Package,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws {
        try HK4eResources.ensureDirs()

        let dir = installDirectory(for: package)
        if installedVersion(in: dir) == package.version, isInstalledFilesPresent(in: dir) {
            progress?(1)
            return
        }

        if fm.fileExists(atPath: dir.path(percentEncoded: false)) {
            try? fm.removeItem(at: dir)
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let archiveLocalURL = dir.appending(path: package.archiveName)
        try await RemoteDownloader.downloadOnce(url: package.archiveURL, destination: archiveLocalURL) { frac in
            progress?(min(max(frac * 0.8, 0.0), 0.8))
        }

        if let expected = package.archiveSHA256 {
            try verifySHA256(of: archiveLocalURL, expected: expected)
        }

        switch package {
        case .upstream074:
            try extractUpstream(base: "dxmt-v0.74-builtin-signed", from: archiveLocalURL, to: dir)
        case .upstream080:
            try extractUpstream(base: "v0.80", from: archiveLocalURL, to: dir)
        case .yaagl654f547:
            try extractYaagl(from: archiveLocalURL, to: dir)
        }

        try? fm.removeItem(at: archiveLocalURL)
        markInstalled(in: dir, version: package.version)
        progress?(1)
    }

    private static func markInstalled(in dir: URL, version: String) {
        guard let data = version.data(using: .utf8) else { return }
        try? data.write(to: dir.appending(path: "installed-version.txt"))
    }

    private static func verifySHA256(of url: URL, expected: String) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if data.isEmpty {
                break
            }
            hasher.update(data: data)
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest.caseInsensitiveCompare(expected) == .orderedSame else {
            throw HK4eDXMTError.checksumMismatch
        }
    }

    /// Dawn-signed DXMT archives use `<base>/{x86_64-windows,x86_64-unix}/...`
    /// (0.74 uses `dxmt-v0.74-builtin-signed`, 0.80 uses `v0.80`).
    private static func extractUpstream(base: String, from archive: URL, to dir: URL) throws {
        let win = "\(base)/x86_64-windows"
        let unix = "\(base)/x86_64-unix"
        let paths = windowsFiles.map { "\(win)/\($0)" } + ["\(unix)/winemetal.so"]

        try Tar.extract(
            tarBall: archive,
            toURL: dir,
            paths: paths,
            stripComponents: 2,
            useWildcards: false
        )
    }

    /// YAAGL ships a zip that contains a single `.tar.gz` payload rooted at
    /// the pinned commit directory.
    private static func extractYaagl(from archive: URL, to dir: URL) throws {
        let staging = dir.appending(path: "download-staging", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        try HK4eZip.extract(zipURL: archive, to: staging)

        guard let payload = try fm.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)
            .first(where: { $0.lastPathComponent.hasSuffix(".tar.gz") }) else {
            throw HK4eDXMTError.packageLayoutUnrecognized
        }

        let payloadDir = staging.appending(path: "payload", directoryHint: .isDirectory)
        try fm.createDirectory(at: payloadDir, withIntermediateDirectories: true)
        try Tar.untar(tarBall: payload, toURL: payloadDir)

        let commitDir = payloadDir.appending(path: yaaglCommit, directoryHint: .isDirectory)
        let windowsDir = commitDir.appending(path: "x86_64-windows", directoryHint: .isDirectory)
        let unixDir = commitDir.appending(path: "x86_64-unix", directoryHint: .isDirectory)

        for name in windowsFiles {
            try copyIfPresent(from: windowsDir.appending(path: name), to: dir.appending(path: name))
        }
        try copyIfPresent(from: unixDir.appending(path: "winemetal.so"), to: dir.appending(path: "winemetal.so"))
    }

    private static func copyIfPresent(from src: URL, to dst: URL) throws {
        guard fm.fileExists(atPath: src.path(percentEncoded: false)) else { return }
        if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
            try? fm.removeItem(at: dst)
        }
        try FileCopy.copyItem(at: src, to: dst, replacing: true)
    }

    // MARK: - Prefix injection

    public static func applyToPrefix(prefixURL: URL, runtime: WineRuntime?) throws {
        guard let sourceDir = installDirectory(for: runtime) else { return }
        try applyToPrefix(prefixURL: prefixURL, sourceDirectory: sourceDir)
    }

    private static func applyToPrefix(prefixURL: URL, sourceDirectory: URL) throws {
        let system32 = prefixURL.appendingPathComponent("drive_c/windows/system32", isDirectory: true)
        guard fm.fileExists(atPath: system32.path(percentEncoded: false)) else { return }

        // If this prefix was previously patched using the legacy strategy,
        // restore the original D3D DLLs so runtime builtin patching can take effect.
        restoreBackups(in: system32, names: ["d3d10core.dll", "d3d11.dll", "dxgi.dll"])

        // Only winemetal.dll is copied to system32; the D3D DLLs live in the
        // runtime builtin directory and are resolved by Wine's default search.
        for name in ["winemetal.dll"] {
            let src = sourceDirectory.appending(path: name)
            let dst = system32.appending(path: name)
            let bak = system32.appending(path: name + ".bak")

            guard fm.fileExists(atPath: src.path(percentEncoded: false)) else { continue }
            if fm.fileExists(atPath: dst.path(percentEncoded: false)), isUpToDate(src: src, dst: dst) {
                continue
            }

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

    // MARK: - Runtime injection

    public static func applyToRuntime(runtimeRoot: URL, runtime: WineRuntime?) {
        guard let sourceDir = installDirectory(for: runtime) else { return }
        applyToRuntime(runtimeRoot: runtimeRoot, sourceDirectory: sourceDir)
    }

    private static func applyToRuntime(runtimeRoot: URL, sourceDirectory: URL) {
        let builtinDir = runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows", isDirectory: true)

        // Patch the builtin D3D DLLs into the runtime (YAAGL-style).
        if fm.fileExists(atPath: builtinDir.path(percentEncoded: false)) {
            for name in ["d3d10core.dll", "d3d11.dll", "dxgi.dll", "nvngx.dll"] {
                copyWithBackup(
                    src: sourceDirectory.appending(path: name),
                    dst: builtinDir.appending(path: name)
                )
            }
        }

        let winemetalDLLDst = runtimeRoot.appendingPathComponent("lib/wine/x86_64-windows/winemetal.dll", isDirectory: false)
        let winemetalSODst = runtimeRoot.appendingPathComponent("lib/wine/x86_64-unix/winemetal.so", isDirectory: false)

        copyWithBackup(src: sourceDirectory.appending(path: "winemetal.dll"), dst: winemetalDLLDst)
        copyWithBackup(src: sourceDirectory.appending(path: "winemetal.so"), dst: winemetalSODst)
    }

    public static func revertRuntime(runtimeRoot: URL) {
        let root = runtimeRoot
        let targets = [
            root.appendingPathComponent("lib/wine/x86_64-windows/d3d10core.dll", isDirectory: false),
            root.appendingPathComponent("lib/wine/x86_64-windows/d3d11.dll", isDirectory: false),
            root.appendingPathComponent("lib/wine/x86_64-windows/dxgi.dll", isDirectory: false),
            root.appendingPathComponent("lib/wine/x86_64-windows/nvngx.dll", isDirectory: false),
            root.appendingPathComponent("lib/wine/x86_64-windows/winemetal.dll", isDirectory: false),
            root.appendingPathComponent("lib/wine/x86_64-unix/winemetal.so", isDirectory: false)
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

    private static func copyWithBackup(src: URL, dst: URL) {
        guard fm.fileExists(atPath: src.path(percentEncoded: false)) else { return }
        guard fm.fileExists(atPath: dst.deletingLastPathComponent().path(percentEncoded: false)) else { return }
        if fm.fileExists(atPath: dst.path(percentEncoded: false)), isUpToDate(src: src, dst: dst) {
            return
        }

        let bak = URL(fileURLWithPath: dst.path(percentEncoded: false) + ".bak")
        if fm.fileExists(atPath: dst.path(percentEncoded: false)), !fm.fileExists(atPath: bak.path(percentEncoded: false)) {
            try? fm.moveItem(at: dst, to: bak)
        }
        if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
            try? fm.removeItem(at: dst)
        }
        try? FileCopy.copyItem(at: src, to: dst, replacing: true)
    }

    /// FileCopy preserves the source timestamps. Matching size and mtime lets
    /// a launch reuse the already-injected DLLs instead of copying ~40 MB on
    /// every start while still replacing files when the package changes.
    private static func isUpToDate(src: URL, dst: URL) -> Bool {
        guard let srcAttrs = try? fm.attributesOfItem(atPath: src.path(percentEncoded: false)),
              let dstAttrs = try? fm.attributesOfItem(atPath: dst.path(percentEncoded: false)),
              let srcSize = srcAttrs[.size] as? NSNumber,
              let dstSize = dstAttrs[.size] as? NSNumber,
              srcSize == dstSize,
              let srcDate = srcAttrs[.modificationDate] as? Date,
              let dstDate = dstAttrs[.modificationDate] as? Date else {
            return false
        }
        return abs(srcDate.timeIntervalSince(dstDate)) < 1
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
}
