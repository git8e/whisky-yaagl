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
/// The Vintner runtime (revision 7 and later) launches games through a
/// per-game application bundle, so the Dock gets the correct name and icon
/// from LaunchServices. `winemac.drv` then publishes the game process's tile
/// immediately and bounces it until the first window appears. Older runtimes
/// keep the launch beacon path.
public enum WineDockIcon {
    /// Whether the selected runtime can own the Dock tile from the Wine process.
    public static func supportsNativeDock(for bottle: Bottle) -> Bool {
        guard bottle.settings.wineRuntimeId != WineRuntimes.whiskyDefaultId,
              let runtime = WineRuntimes.runtime(id: bottle.settings.wineRuntimeId) else {
            return false
        }
        // `nativeGameMode` marks the bundle-capable runtime. Requiring it here
        // keeps older native-icon runtimes on their proven beacon path.
        return runtime.nativeDockIcon == true && runtime.nativeGameMode == true
    }

    /// Add the opt-in environment needed by the runtime bundle and return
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
        if environment["WHISKY_DOCK_CLAIM"] == nil {
            let claim = FileManager.default.temporaryDirectory
                .appending(
                    path: "whisky-dock-\(UUID().uuidString).claim",
                    directoryHint: .notDirectory
                )
            environment["WHISKY_DOCK_CLAIM"] = claim.path(percentEncoded: false)
        }
        return true
    }
}
