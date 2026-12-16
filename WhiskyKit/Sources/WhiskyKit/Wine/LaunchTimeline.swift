//
//  LaunchTimeline.swift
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

import Foundation

/// Records elapsed-time markers for a launch in the active log session.
///
/// The markers make it possible to separate app-side preparation from Wine,
/// game loader, and first-window latency without adding noise to the UI.
public struct LaunchTimeline: Sendable {
    private let startDate: Date
    private let label: String

    public init(startDate: Date = Date(), label: String) {
        self.startDate = startDate
        self.label = label
    }

    public func mark(_ event: String) {
        let elapsed = Date().timeIntervalSince(startDate)
        let line = String(format: "[launch %@ +%.3fs] %@\n", label, elapsed, event)
        Wine.appendToCurrentLog(line)
    }
}
