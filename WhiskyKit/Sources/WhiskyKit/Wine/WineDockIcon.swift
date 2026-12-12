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
/// Runtimes with patch `0017` template the application icon themselves and can
/// become a regular macOS application as soon as the icon is available. In that
/// case the launcher must not open a second launch-beacon app: doing so is what
/// produces two Dock tiles during a long game startup.
public enum WineDockIcon {
    /// Whether the selected runtime can own the Dock tile from the Wine process.
    public static func supportsNativeDock(for bottle: Bottle) -> Bool {
        guard bottle.settings.wineRuntimeId != WineRuntimes.whiskyDefaultId,
              let runtime = WineRuntimes.runtime(id: bottle.settings.wineRuntimeId) else {
            return false
        }
        return runtime.nativeDockIcon == true
    }

    /// Add the opt-in environment needed by `0017` and return whether the
    /// caller should skip `WineLaunchBundle`.
    ///
    /// `WHISKY_DOCK_CLAIM` is unique per launch. Wine uses it with `O_EXCL` so
    /// a multi-process game still publishes only one Dock tile.
    @discardableResult
    public static func prepare(
        for bottle: Bottle,
        environment: inout [String: String]
    ) -> Bool {
        guard supportsNativeDock(for: bottle) else { return false }

        environment["WHISKY_DOCK_BOUNCE"] = "1"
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
