//
//  BottleSettings.swift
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
import SemanticVersion
import os.log

public struct PinnedProgram: Codable, Hashable, Equatable {
    public var name: String
    public var url: URL?
    public var removable: Bool

    public init(name: String, url: URL) {
        self.name = name
        self.url = url
        do {
            let volume = try url.resourceValues(forKeys: [.volumeURLKey]).volume
            self.removable = try !(volume?.resourceValues(forKeys: [.volumeIsInternalKey]).volumeIsInternal ?? false)
        } catch {
            self.removable = false
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.url = try container.decodeIfPresent(URL.self, forKey: .url)
        self.removable = try container.decodeIfPresent(Bool.self, forKey: .removable) ?? false
    }
}

public struct BottleInfo: Codable, Equatable {
    var name: String = "Bottle"
    var pins: [PinnedProgram] = []
    var blocklist: [URL] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Bottle"
        self.pins = try container.decodeIfPresent([PinnedProgram].self, forKey: .pins) ?? []
        self.blocklist = try container.decodeIfPresent([URL].self, forKey: .blocklist) ?? []
    }
}

public enum WinVersion: String, CaseIterable, Codable, Sendable {
    case winXP = "winxp64"
    case win7 = "win7"
    case win8 = "win8"
    case win81 = "win81"
    case win10 = "win10"
    case win11 = "win11"

    public func pretty() -> String {
        switch self {
        case .winXP:
            return "Windows XP"
        case .win7:
            return "Windows 7"
        case .win8:
            return "Windows 8"
        case .win81:
            return "Windows 8.1"
        case .win10:
            return "Windows 10"
        case .win11:
            return "Windows 11"
        }
    }
}

public enum EnhancedSync: Codable, Equatable {
    case none, esync, msync
}

public struct BottleWineConfig: Codable, Equatable {
    static let defaultWineVersion = SemanticVersion(7, 7, 0)
    var wineVersion: SemanticVersion = Self.defaultWineVersion
    var windowsVersion: WinVersion = .win10
    var enhancedSync: EnhancedSync = .msync
    var avxEnabled: Bool = false
    var proxyEnabled: Bool = false
    var proxyHost: String = ""
    var proxyPort: String = ""
    var runtimeId: String = WineRuntimes.whiskyDefaultId
    var winemacClipCursorResetFix: Bool = false
    // Experimental: keep Wine's audio on the macOS system default output.
    var audioFollowEnabled: Bool = false

    public init() {}

    // swiftlint:disable line_length
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.wineVersion = try container.decodeIfPresent(SemanticVersion.self, forKey: .wineVersion) ?? Self.defaultWineVersion
        self.windowsVersion = try container.decodeIfPresent(WinVersion.self, forKey: .windowsVersion) ?? .win10
        self.enhancedSync = try container.decodeIfPresent(EnhancedSync.self, forKey: .enhancedSync) ?? .msync
        self.avxEnabled = try container.decodeIfPresent(Bool.self, forKey: .avxEnabled) ?? false
        self.proxyEnabled = try container.decodeIfPresent(Bool.self, forKey: .proxyEnabled) ?? false
        self.proxyHost = try container.decodeIfPresent(String.self, forKey: .proxyHost) ?? ""
        self.proxyPort = try container.decodeIfPresent(String.self, forKey: .proxyPort) ?? ""
        self.runtimeId = try container.decodeIfPresent(String.self, forKey: .runtimeId) ?? WineRuntimes.whiskyDefaultId
        self.winemacClipCursorResetFix = try container.decodeIfPresent(
            Bool.self,
            forKey: .winemacClipCursorResetFix
        ) ?? false
        self.audioFollowEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .audioFollowEnabled
        ) ?? false
    }
    // swiftlint:enable line_length
}

public struct BottleMetalConfig: Codable, Equatable {
    var metalHud: Bool = false
    var metalTrace: Bool = false
    var dxrEnabled: Bool = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.metalHud = try container.decodeIfPresent(Bool.self, forKey: .metalHud) ?? false
        self.metalTrace = try container.decodeIfPresent(Bool.self, forKey: .metalTrace) ?? false
        self.dxrEnabled = try container.decodeIfPresent(Bool.self, forKey: .dxrEnabled) ?? false
    }
}

public enum DXVKHUD: Codable, Equatable {
    case full, partial, fps, off
}

public struct BottleDXVKConfig: Codable, Equatable {
    var dxvk: Bool = false
    var dxvkAsync: Bool = true
    var dxvkHud: DXVKHUD = .off

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.dxvk = try container.decodeIfPresent(Bool.self, forKey: .dxvk) ?? false
        self.dxvkAsync = try container.decodeIfPresent(Bool.self, forKey: .dxvkAsync) ?? true
        self.dxvkHud = try container.decodeIfPresent(DXVKHUD.self, forKey: .dxvkHud) ?? .off
    }
}

public struct BottleHK4eConfig: Codable, Equatable {
    var region: HK4eGame.Region = .os
    // YAAGL "Launch Fix" equivalent. Implemented via temporary proxy override.
    var launchFixBlockNetwork: Bool = false
    var steamPatch: Bool = false
    var customResolutionEnabled: Bool = false
    var customResolutionWidth: Int = 1920
    var customResolutionHeight: Int = 1080
    var gameExecutableURL: URL?
    var certificateImportEnabled: Bool = true
    var leftCommandIsCtrl: Bool = false
    var enableHDR: Bool = false
    var enableNVExtension: Bool = false

    var launchPatchingEnabled: Bool = false
    var removeCrashFiles: Bool = true
    var dxmtInjectionEnabled: Bool = true
    var dxvkInjectionEnabled: Bool = false
    var reshadeEnabled: Bool = false

    var fpsUnlockEnabled: Bool = false
    var fpsUnlockTarget: Int = 120
    var fpsUnlockPowerSave: Bool = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.region = try container.decodeIfPresent(HK4eGame.Region.self, forKey: .region) ?? .os
        self.launchFixBlockNetwork = try container.decodeIfPresent(Bool.self, forKey: .launchFixBlockNetwork) ?? false
        self.steamPatch = try container.decodeIfPresent(Bool.self, forKey: .steamPatch) ?? false
        self.customResolutionEnabled = try container.decodeIfPresent(Bool.self, forKey: .customResolutionEnabled) ?? false
        self.customResolutionWidth = try container.decodeIfPresent(Int.self, forKey: .customResolutionWidth) ?? 1920
        self.customResolutionHeight = try container.decodeIfPresent(Int.self, forKey: .customResolutionHeight) ?? 1080
        self.gameExecutableURL = try container.decodeIfPresent(URL.self, forKey: .gameExecutableURL)
        self.certificateImportEnabled = try container.decodeIfPresent(Bool.self, forKey: .certificateImportEnabled) ?? true
        self.leftCommandIsCtrl = try container.decodeIfPresent(Bool.self, forKey: .leftCommandIsCtrl) ?? false
        self.enableHDR = try container.decodeIfPresent(Bool.self, forKey: .enableHDR) ?? false
        self.enableNVExtension = try container.decodeIfPresent(Bool.self, forKey: .enableNVExtension) ?? false
        self.launchPatchingEnabled = try container.decodeIfPresent(Bool.self, forKey: .launchPatchingEnabled) ?? false
        self.removeCrashFiles = try container.decodeIfPresent(Bool.self, forKey: .removeCrashFiles) ?? true
        self.dxmtInjectionEnabled = try container.decodeIfPresent(Bool.self, forKey: .dxmtInjectionEnabled) ?? true
        self.dxvkInjectionEnabled = try container.decodeIfPresent(Bool.self, forKey: .dxvkInjectionEnabled) ?? false
        self.reshadeEnabled = try container.decodeIfPresent(Bool.self, forKey: .reshadeEnabled) ?? false
        self.fpsUnlockEnabled = try container.decodeIfPresent(Bool.self, forKey: .fpsUnlockEnabled) ?? false
        self.fpsUnlockTarget = min(
            max(try container.decodeIfPresent(Int.self, forKey: .fpsUnlockTarget) ?? 120, 30),
            240
        )
        self.fpsUnlockPowerSave = try container.decodeIfPresent(Bool.self, forKey: .fpsUnlockPowerSave) ?? false
    }
}

public struct BottleNAPConfig: Codable, Equatable {
    var region: NapGame.Region = .os
    var launchFixBlockNetwork: Bool = true
    var customResolutionEnabled: Bool = false
    var customResolutionWidth: Int = 1920
    var customResolutionHeight: Int = 1080
    var gameExecutableURL: URL?
    var fixWebview: Bool = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.region = try container.decodeIfPresent(NapGame.Region.self, forKey: .region) ?? .os
        self.launchFixBlockNetwork = try container.decodeIfPresent(Bool.self, forKey: .launchFixBlockNetwork) ?? true
        self.customResolutionEnabled = try container.decodeIfPresent(Bool.self, forKey: .customResolutionEnabled) ?? false
        self.customResolutionWidth = try container.decodeIfPresent(Int.self, forKey: .customResolutionWidth) ?? 1920
        self.customResolutionHeight = try container.decodeIfPresent(Int.self, forKey: .customResolutionHeight) ?? 1080
        self.gameExecutableURL = try container.decodeIfPresent(URL.self, forKey: .gameExecutableURL)
        self.fixWebview = try container.decodeIfPresent(Bool.self, forKey: .fixWebview) ?? true
    }
}

public struct BottleHKRPGConfig: Codable, Equatable {
    var region: HKRPGGame.Region = .os
    var launchFixBlockNetwork: Bool = false
    var gameExecutableURL: URL?

    // Mirrors YAAGL behavior: these are applied at launch.
    var launchPatchingEnabled: Bool = true
    var fixWebview: Bool = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.region = try container.decodeIfPresent(HKRPGGame.Region.self, forKey: .region) ?? .os
        self.launchFixBlockNetwork = try container.decodeIfPresent(Bool.self, forKey: .launchFixBlockNetwork) ?? false
        self.gameExecutableURL = try container.decodeIfPresent(URL.self, forKey: .gameExecutableURL)
        self.launchPatchingEnabled = try container.decodeIfPresent(Bool.self, forKey: .launchPatchingEnabled) ?? true
        self.fixWebview = try container.decodeIfPresent(Bool.self, forKey: .fixWebview) ?? true
    }
}

public enum BottleGamePreset: String, Codable, Sendable {
    case hk4e
    case nap
    case hkrpg
}

public struct BottleSettings: Codable, Equatable {
    static let defaultFileVersion = SemanticVersion(1, 0, 0)

    private enum CodingKeys: String, CodingKey {
        case fileVersion
        case info
        case wineConfig
        case metalConfig
        case dxvkConfig
        case hk4eConfig
        case napConfig
        case hkrpgConfig
        case gamePresetConfig = "gamePreset"
    }

    var fileVersion: SemanticVersion = Self.defaultFileVersion
    private var info: BottleInfo
    private var wineConfig: BottleWineConfig
    private var metalConfig: BottleMetalConfig
    private var dxvkConfig: BottleDXVKConfig
    private var hk4eConfig: BottleHK4eConfig
    private var napConfig: BottleNAPConfig
    private var hkrpgConfig: BottleHKRPGConfig
    private var gamePresetConfig: BottleGamePreset

    public init() {
        self.info = BottleInfo()
        self.wineConfig = BottleWineConfig()
        self.metalConfig = BottleMetalConfig()
        self.dxvkConfig = BottleDXVKConfig()
        self.hk4eConfig = BottleHK4eConfig()
        self.napConfig = BottleNAPConfig()
        self.hkrpgConfig = BottleHKRPGConfig()
        self.gamePresetConfig = .hk4e
    }

    // swiftlint:disable line_length
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedPreset = try container.decodeIfPresent(BottleGamePreset.self, forKey: .gamePresetConfig)
        self.fileVersion = try container.decodeIfPresent(SemanticVersion.self, forKey: .fileVersion) ?? Self.defaultFileVersion
        self.info = try container.decodeIfPresent(BottleInfo.self, forKey: .info) ?? BottleInfo()
        self.wineConfig = try container.decodeIfPresent(BottleWineConfig.self, forKey: .wineConfig) ?? BottleWineConfig()
        self.metalConfig = try container.decodeIfPresent(BottleMetalConfig.self, forKey: .metalConfig) ?? BottleMetalConfig()
        self.dxvkConfig = try container.decodeIfPresent(BottleDXVKConfig.self, forKey: .dxvkConfig) ?? BottleDXVKConfig()

        let hk4eConfig = try container.decodeIfPresent(BottleHK4eConfig.self, forKey: .hk4eConfig) ?? BottleHK4eConfig()
        let napConfig = try container.decodeIfPresent(BottleNAPConfig.self, forKey: .napConfig) ?? BottleNAPConfig()
        let hkrpgConfig = try container.decodeIfPresent(BottleHKRPGConfig.self, forKey: .hkrpgConfig) ?? BottleHKRPGConfig()

        self.hk4eConfig = hk4eConfig
        self.napConfig = napConfig
        self.hkrpgConfig = hkrpgConfig

        let inferredPreset: BottleGamePreset = {
            if hkrpgConfig.gameExecutableURL != nil,
               hk4eConfig.gameExecutableURL == nil,
               napConfig.gameExecutableURL == nil {
                return .hkrpg
            }
            if napConfig.gameExecutableURL != nil,
               hk4eConfig.gameExecutableURL == nil {
                return .nap
            }
            return .hk4e
        }()

        self.gamePresetConfig = decodedPreset ?? inferredPreset
    }
    // swiftlint:enable line_length

    /// The name of this bottle
    public var name: String {
        get { return info.name }
        set { info.name = newValue }
    }

    /// The version of wine used by this bottle
    public var wineVersion: SemanticVersion {
        get { return wineConfig.wineVersion }
        set { wineConfig.wineVersion = newValue }
    }

    /// Which Wine runtime installation is used by this bottle
    public var wineRuntimeId: String {
        get { return wineConfig.runtimeId }
        set { wineConfig.runtimeId = newValue }
    }

    /// Optional workaround for the winemac ClipCursor reset bug in Wine < 11.10.
    public var winemacClipCursorResetFixEnabled: Bool {
        get { return wineConfig.winemacClipCursorResetFix }
        set { wineConfig.winemacClipCursorResetFix = newValue }
    }

    /// Experimental: keep the running game on the macOS system default audio output.
    public var audioFollowEnabled: Bool {
        get { return wineConfig.audioFollowEnabled }
        set { wineConfig.audioFollowEnabled = newValue }
    }

    public var gamePreset: BottleGamePreset {
        get { gamePresetConfig }
        set { gamePresetConfig = newValue }
    }

    /// The version of windows used by this bottle
    public var windowsVersion: WinVersion {
        get { return wineConfig.windowsVersion }
        set { wineConfig.windowsVersion = newValue }
    }

    public var avxEnabled: Bool {
        get { return wineConfig.avxEnabled }
        set { wineConfig.avxEnabled = newValue }
    }

    public var proxyEnabled: Bool {
        get { return wineConfig.proxyEnabled }
        set { wineConfig.proxyEnabled = newValue }
    }

    public var proxyHost: String {
        get { return wineConfig.proxyHost }
        set { wineConfig.proxyHost = newValue }
    }

    public var proxyPort: String {
        get { return wineConfig.proxyPort }
        set { wineConfig.proxyPort = newValue }
    }

    public var proxyServer: String {
        get {
            let host = wineConfig.proxyHost.trimmingCharacters(in: .whitespacesAndNewlines)
            let port = wineConfig.proxyPort.trimmingCharacters(in: .whitespacesAndNewlines)
            if host.isEmpty { return "" }
            if port.isEmpty { return host }
            return "\(host):\(port)"
        }
        set {
            let parts = newValue.split(separator: ":", maxSplits: 1).map(String.init)
            wineConfig.proxyHost = parts.first ?? ""
            wineConfig.proxyPort = parts.count > 1 ? parts[1] : ""
        }
    }

    /// The pinned programs on this bottle
    public var pins: [PinnedProgram] {
        get { return info.pins }
        set { info.pins = newValue }
    }

    /// The blocked applicaitons on this bottle
    public var blocklist: [URL] {
        get { return info.blocklist }
        set { info.blocklist = newValue }
    }

    public var enhancedSync: EnhancedSync {
        get { return wineConfig.enhancedSync }
        set { wineConfig.enhancedSync = newValue }
    }

    public var metalHud: Bool {
        get { return metalConfig.metalHud }
        set { metalConfig.metalHud = newValue }
    }

    public var metalTrace: Bool {
        get { return metalConfig.metalTrace }
        set { metalConfig.metalTrace = newValue }
    }

    public var dxrEnabled: Bool {
        get { return metalConfig.dxrEnabled }
        set { metalConfig.dxrEnabled = newValue }
    }

    public var dxvk: Bool {
        get { return dxvkConfig.dxvk }
        set { dxvkConfig.dxvk = newValue }
    }

    public var dxvkAsync: Bool {
        get { return dxvkConfig.dxvkAsync }
        set { dxvkConfig.dxvkAsync = newValue }
    }

    public var dxvkHud: DXVKHUD {
        get {  return dxvkConfig.dxvkHud }
        set { dxvkConfig.dxvkHud = newValue }
    }

    public var hk4eSteamPatch: Bool {
        get { return hk4eConfig.steamPatch }
        set { hk4eConfig.steamPatch = newValue }
    }

    public var hk4eLaunchFixBlockNetwork: Bool {
        get { return hk4eConfig.launchFixBlockNetwork }
        set { hk4eConfig.launchFixBlockNetwork = newValue }
    }

    public var hk4eRegion: HK4eGame.Region {
        get { return hk4eConfig.region }
        set { hk4eConfig.region = newValue }
    }

    public var hk4eCustomResolutionEnabled: Bool {
        get { return hk4eConfig.customResolutionEnabled }
        set { hk4eConfig.customResolutionEnabled = newValue }
    }

    public var hk4eCustomResolutionWidth: Int {
        get { return hk4eConfig.customResolutionWidth }
        set { hk4eConfig.customResolutionWidth = newValue }
    }

    public var hk4eCustomResolutionHeight: Int {
        get { return hk4eConfig.customResolutionHeight }
        set { hk4eConfig.customResolutionHeight = newValue }
    }

    public var hk4eGameExecutableURL: URL? {
        get { return hk4eConfig.gameExecutableURL }
        set { hk4eConfig.gameExecutableURL = newValue }
    }

    public var hk4eCertificateImportEnabled: Bool {
        get { return hk4eConfig.certificateImportEnabled }
        set { hk4eConfig.certificateImportEnabled = newValue }
    }

    public var hk4eLeftCommandIsCtrl: Bool {
        get { return hk4eConfig.leftCommandIsCtrl }
        set { hk4eConfig.leftCommandIsCtrl = newValue }
    }

    public var hk4eEnableHDR: Bool {
        get { return hk4eConfig.enableHDR }
        set { hk4eConfig.enableHDR = newValue }
    }

    public var hk4eEnableNVExtension: Bool {
        get { return hk4eConfig.enableNVExtension }
        set { hk4eConfig.enableNVExtension = newValue }
    }

    public var hk4eLaunchPatchingEnabled: Bool {
        get { return hk4eConfig.launchPatchingEnabled }
        set { hk4eConfig.launchPatchingEnabled = newValue }
    }

    public var hk4eRemoveCrashFiles: Bool {
        get { return hk4eConfig.removeCrashFiles }
        set { hk4eConfig.removeCrashFiles = newValue }
    }

    public var hk4eDXMTInjectionEnabled: Bool {
        get { return hk4eConfig.dxmtInjectionEnabled }
        set { hk4eConfig.dxmtInjectionEnabled = newValue }
    }

    public var hk4eDXVKInjectionEnabled: Bool {
        get { return hk4eConfig.dxvkInjectionEnabled }
        set { hk4eConfig.dxvkInjectionEnabled = newValue }
    }

    public var hk4eReshadeEnabled: Bool {
        get { return hk4eConfig.reshadeEnabled }
        set { hk4eConfig.reshadeEnabled = newValue }
    }

    public var hk4eFPSUnlockEnabled: Bool {
        get { return hk4eConfig.fpsUnlockEnabled }
        set { hk4eConfig.fpsUnlockEnabled = newValue }
    }

    public var hk4eFPSUnlockTarget: Int {
        get { return hk4eConfig.fpsUnlockTarget }
        set { hk4eConfig.fpsUnlockTarget = min(max(newValue, 30), 240) }
    }

    public var hk4eFPSUnlockPowerSave: Bool {
        get { return hk4eConfig.fpsUnlockPowerSave }
        set { hk4eConfig.fpsUnlockPowerSave = newValue }
    }

    public var hkrpgRegion: HKRPGGame.Region {
        get { return hkrpgConfig.region }
        set { hkrpgConfig.region = newValue }
    }

    public var hkrpgLaunchFixBlockNetwork: Bool {
        get { return hkrpgConfig.launchFixBlockNetwork }
        set { hkrpgConfig.launchFixBlockNetwork = newValue }
    }

    public var hkrpgLaunchPatchingEnabled: Bool {
        get { return hkrpgConfig.launchPatchingEnabled }
        set { hkrpgConfig.launchPatchingEnabled = newValue }
    }

    public var hkrpgFixWebview: Bool {
        get { return hkrpgConfig.fixWebview }
        set { hkrpgConfig.fixWebview = newValue }
    }

    public var hkrpgGameExecutableURL: URL? {
        get { return hkrpgConfig.gameExecutableURL }
        set { hkrpgConfig.gameExecutableURL = newValue }
    }

    public var napRegion: NapGame.Region {
        get { return napConfig.region }
        set { napConfig.region = newValue }
    }

    public var napLaunchFixBlockNetwork: Bool {
        get { return napConfig.launchFixBlockNetwork }
        set { napConfig.launchFixBlockNetwork = newValue }
    }

    public var napCustomResolutionEnabled: Bool {
        get { return napConfig.customResolutionEnabled }
        set { napConfig.customResolutionEnabled = newValue }
    }

    public var napCustomResolutionWidth: Int {
        get { return napConfig.customResolutionWidth }
        set { napConfig.customResolutionWidth = newValue }
    }

    public var napCustomResolutionHeight: Int {
        get { return napConfig.customResolutionHeight }
        set { napConfig.customResolutionHeight = newValue }
    }

    public var napGameExecutableURL: URL? {
        get { return napConfig.gameExecutableURL }
        set { napConfig.gameExecutableURL = newValue }
    }

    public var napFixWebview: Bool {
        get { return napConfig.fixWebview }
        set { napConfig.fixWebview = newValue }
    }

    @discardableResult
    public static func decode(from metadataURL: URL) throws -> BottleSettings {
        guard FileManager.default.fileExists(atPath: metadataURL.path(percentEncoded: false)) else {
            let decoder = PropertyListDecoder()
            let settings = try decoder.decode(BottleSettings.self, from: Data(contentsOf: metadataURL))
            try settings.encode(to: metadataURL)
            return settings
        }

        let decoder = PropertyListDecoder()
        let data = try Data(contentsOf: metadataURL)
        var settings = try decoder.decode(BottleSettings.self, from: data)

        guard settings.fileVersion == BottleSettings.defaultFileVersion else {
            Logger.wineKit.warning("Invalid file version `\(settings.fileVersion)`")
            settings = BottleSettings()
            try settings.encode(to: metadataURL)
            return settings
        }

        return settings
    }

    func encode(to metadataUrl: URL) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        let data = try encoder.encode(self)
        try data.write(to: metadataUrl)
    }

    // swiftlint:disable:next cyclomatic_complexity
    public func environmentVariables(wineEnv: inout [String: String]) {
        if dxvk {
            wineEnv.updateValue("dxgi,d3d9,d3d10core,d3d11=n,b", forKey: "WINEDLLOVERRIDES")
            switch dxvkHud {
            case .full:
                wineEnv.updateValue("full", forKey: "DXVK_HUD")
            case .partial:
                wineEnv.updateValue("devinfo,fps,frametimes", forKey: "DXVK_HUD")
            case .fps:
                wineEnv.updateValue("fps", forKey: "DXVK_HUD")
            case .off:
                break
            }
        }

        if dxvkAsync {
            wineEnv.updateValue("1", forKey: "DXVK_ASYNC")
        }

        switch enhancedSync {
        case .none:
            break
        case .esync:
            wineEnv.updateValue("1", forKey: "WINEESYNC")
        case .msync:
            wineEnv.updateValue("1", forKey: "WINEMSYNC")
            // D3DM detects ESYNC and changes behaviour accordingly
            // so we have to lie to it so that it doesn't break
            // under MSYNC. Values hardcoded in lid3dshared.dylib
            wineEnv.updateValue("1", forKey: "WINEESYNC")
        }

        if metalHud {
            wineEnv.updateValue("1", forKey: "MTL_HUD_ENABLED")
        }

        if metalTrace {
            wineEnv.updateValue("1", forKey: "METAL_CAPTURE_ENABLED")
        }

        if avxEnabled {
            wineEnv.updateValue("1", forKey: "ROSETTA_ADVERTISE_AVX")
        }

        if dxrEnabled {
            wineEnv.updateValue("1", forKey: "D3DM_SUPPORT_DXR")
        }
    }
}
