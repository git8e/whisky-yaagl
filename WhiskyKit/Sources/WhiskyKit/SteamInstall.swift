//
//  SteamInstall.swift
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

/// Download and detection metadata for the Windows Steam client.
public enum SteamInstall {
    public static let displayName = "Steam"

    public static let installerURL = url(
        "https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe"
    )

    public static let fallbackInstallerURL = url(
        "https://media.steampowered.com/client/installer/SteamSetup.exe"
    )

    public static let manualDownloadURL = url(
        "https://store.steampowered.com/about/"
    )

    public static let detectionPaths = [
        "Program Files (x86)/Steam/steam.exe",
        "Program Files/Steam/steam.exe"
    ]

    private static func url(_ string: String) -> URL {
        guard let url = URL(string: string) else {
            preconditionFailure("Invalid Steam URL: \(string)")
        }
        return url
    }

    public static func isInstalled(in bottle: Bottle) -> Bool {
        installedExecutable(in: bottle) != nil
    }

    public static func installedExecutable(in bottle: Bottle) -> URL? {
        let fileManager = FileManager.default

        for relativePath in detectionPaths {
            let normalized = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let url = bottle.url.appending(path: normalized, directoryHint: .notDirectory)
            if fileManager.fileExists(atPath: url.path(percentEncoded: false)) {
                return url
            }
        }

        return bottle.programs.first { program in
            let path = program.url.path(percentEncoded: false).lowercased()
            return program.url.lastPathComponent.caseInsensitiveCompare("steam.exe") == .orderedSame
                && path.contains("/steam/")
        }?.url
    }

    /// Adds a normal home-screen pin for Steam if the installer did not create
    /// a Start Menu or desktop shortcut.
    @MainActor
    public static func ensurePinned(in bottle: Bottle) {
        guard let url = installedExecutable(in: bottle) else { return }
        guard !bottle.settings.pins.contains(where: { pin in
            guard let pinURL = pin.url else { return false }
            return pinURL.isSameFile(as: url)
        }) else {
            return
        }

        bottle.settings.pins.append(PinnedProgram(name: displayName, url: url))
    }
}
