//
//  WineDockIcon.swift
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

/// Native Dock icon and startup feedback implemented by `winemac.drv`.
///
/// The Vintner runtime (revision 8 and later) launches games through a
/// per-game application bundle, so the Dock gets the correct name and icon
/// from LaunchServices. The Wine loader publishes the tile at game-process
/// start, and `winemac.drv` bounces it until the first window appears. Older
/// runtimes keep the launch beacon path.
public enum WineDockIcon {
    /// Whether the selected runtime can own the Dock tile from the Wine process.
    public static func supportsNativeDock(for bottle: Bottle) -> Bool {
        guard bottle.settings.wineRuntimeId != WineRuntimes.whiskyDefaultId,
              let runtime = WineRuntimes.runtime(id: bottle.settings.wineRuntimeId) else {
            return false
        }
        // Bundle-capable runtimes are selected by the caller through
        // WineGameMode. Older runtimes that already publish their own icon
        // keep using this native path; runtimes without it keep the beacon.
        return runtime.nativeDockIcon == true
    }

    /// Select the native Dock path for a launch.
    ///
    /// Bundle-capable runtimes use the bundle loader when the helper returned
    /// one. Even if the helper failed, they never fall back to the legacy
    /// launch beacon or the injected icon library: the old path is disabled
    /// for these runtimes. Runtimes that predate the bundle keep their native
    /// icon path.
    public static func prepare(
        for bottle: Bottle,
        gameModeLoader: URL?,
        displayName: String?,
        environment: inout [String: String]
    ) -> Bool {
        if gameModeLoader != nil {
            // The runtime bundle owns the Dock tile. Always skip the legacy
            // beacon here, even if a future manifest forgets nativeDockIcon.
            environment["WHISKY_DOCK_BOUNCE"] = "1"
            if let displayName, !displayName.isEmpty {
                environment["WHISKY_DOCK_NAME"] = displayName
            }
            ensureDockClaim(in: &environment)
            return true
        }
        if WineGameMode.requiresBundle(for: bottle) {
            // A bundle-capable runtime whose helper failed must not fall back
            // to the legacy launch beacon either.
            return true
        }
        return prepare(for: bottle, environment: &environment)
    }

    /// Add the native launch environment needed by the runtime and return
    /// whether the caller should skip `WineLaunchBundle`.
    ///
    /// `WHISKY_DOCK_CLAIM` is unique per launch. Wine uses it with `O_EXCL` so
    /// a multi-process game still publishes only one Dock tile.
    @discardableResult
    public static func prepare(
        for bottle: Bottle,
        displayName: String? = nil,
        environment: inout [String: String]
    ) -> Bool {
        guard supportsNativeDock(for: bottle) else { return false }

        environment["WHISKY_DOCK_BOUNCE"] = "1"
        if let displayName, !displayName.isEmpty {
            environment["WHISKY_DOCK_NAME"] = displayName
        }
        ensureDockClaim(in: &environment)
        return true
    }

    /// Assign one claim path per launch. Wine's loader and winemac.drv use it
    /// with O_EXCL so multi-process games publish exactly one Dock tile.
    private static func ensureDockClaim(in environment: inout [String: String]) {
        guard environment["WHISKY_DOCK_CLAIM"] == nil else { return }
        let claim = FileManager.default.temporaryDirectory
            .appending(
                path: "whisky-dock-\(UUID().uuidString).claim",
                directoryHint: .notDirectory
            )
        environment["WHISKY_DOCK_CLAIM"] = claim.path(percentEncoded: false)
    }
}
