//
//  BottleView.swift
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

import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WhiskyKit

enum BottleStage {
    case config
    case programs
    case processes
    case keyMacros
    case fpsUnlock
}

struct BottleView: View {
    @ObservedObject var bottle: Bottle
    @State private var path = NavigationPath()
    @State private var programLoading: Bool = false
    @State private var showWinetricksSheet: Bool = false
    @State private var hoYoPlayInfo: HoYoPlayContent? = LauncherContent.hoyoPlay
    @State private var hoYoPlayInstalled = false
    @State private var steamInstalled = false

    private let gridLayout = [
        GridItem(
            .adaptive(minimum: PinLayout.cellWidth, maximum: PinLayout.cellWidth),
            spacing: 0,
            alignment: .center
        )
    ]

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { proxy in
                ScrollView {
                    BottleContentLayout(minHeight: proxy.size.height) {
                        LazyVGrid(
                            columns: gridLayout,
                            alignment: .leading,
                            spacing: PinLayout.rowSpacing
                        ) {
                            ForEach(bottle.pinnedPrograms, id: \.id) { pinnedProgram in
                                PinView(
                                    bottle: bottle,
                                    program: pinnedProgram.program,
                                    pin: pinnedProgram.pin,
                                    path: $path
                                )
                            }
                            if let hoYoPlayInfo, !hoYoPlayInstalled {
                                HoYoPlayInstallPinView(bottle: bottle, info: hoYoPlayInfo) {
                                    refreshHoYoPlayInstalledState()
                                }
                            }
                            if !steamInstalled {
                                SteamInstallPinView(bottle: bottle) {
                                    refreshSteamInstalledState()
                                }
                            }
                            PinAddView(bottle: bottle)
                        }
                        // Finder's icon view starts 6 pt from the content edge
                        // and leaves 29 pt above the visible artwork. The cell
                        // centers the 52 pt artwork inside a 64 pt slot, so
                        // 23 pt of outer top padding plus the slot's 6 pt inset
                        // produces the same margin.
                        .padding(.horizontal, 6)
                        .padding(.top, 23)
                        .padding(.bottom, 16)

                        Form {
                            sidebarLink("tab.programs", systemImage: "list.bullet", stage: .programs)
                            sidebarLink("tab.config", systemImage: "gearshape", stage: .config)
                            if bottle.settings.gamePreset == .hk4e {
                                sidebarLink("fpsUnlock.title", systemImage: "speedometer", stage: .fpsUnlock)
                            }
                            sidebarLink("keyMacros.title", systemImage: "keyboard", stage: .keyMacros)
//                            NavigationLink(value: BottleStage.processes) {
//                                Label("tab.processes", systemImage: "hockey.puck.circle")
//                            }
                        }
                        .formStyle(.grouped)
                        .scrollDisabled(true)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .bottomBar {
                HStack {
                    Spacer()
                    Button("button.cDrive") {
                        bottle.openCDrive()
                    }
                    Button("button.taskManager") {
                        bottle.openTaskManager()
                    }
                    Button("button.terminal") {
                        bottle.openTerminal()
                    }
                    Button("button.winetricks") {
                        showWinetricksSheet.toggle()
                    }
                    Button("button.run") {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = false
                        panel.canChooseDirectories = false
                        panel.canChooseFiles = true
                        panel.allowedContentTypes = [UTType.exe,
                                                     UTType(exportedAs: "com.microsoft.msi-installer"),
                                                     UTType(exportedAs: "com.microsoft.bat")]
                        panel.directoryURL = bottle.url.appending(path: "drive_c")
                        panel.begin { result in
                            programLoading = true
                            Task(priority: .userInitiated) {
                                if result == .OK {
                                    if let url = panel.urls.first {
                                        do {
                                            if url.pathExtension == "bat" {
                                                try await Wine.runBatchFile(url: url, bottle: bottle)
                                            } else {
                                                try await Wine.runProgram(at: url, bottle: bottle)
                                            }
                                        } catch {
                                            print("Failed to run external program: \(error)")
                                        }
                                        await MainActor.run {
                                            programLoading = false
                                        }
                                    }
                                } else {
                                    await MainActor.run {
                                        programLoading = false
                                    }
                                }
                                await MainActor.run {
                                    bottle.refreshProgramsAndPinsFromDisk()
                                }
                            }
                        }
                    }
                    .disabled(programLoading)
                    if programLoading {
                        Spacer()
                            .frame(width: 10)
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .padding()
            }
            .onAppear {
                bottle.refreshProgramsAndPinsFromDisk()
                refreshHoYoPlayInstalledState()
                refreshSteamInstalledState()
                if bottle.settings.gamePreset == .hk4e {
                    // Resume the host-side monitor after an app restart. It
                    // only starts the helper once the game process is present.
                    HK4eFPSUnlock.applyConfiguration(bottle: bottle)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                // HoYoPlay can finish installing or launching a game while
                // Whisky is in the background. Re-scan on return so the game
                // is adopted and pinned for a direct, patched launch.
                if hoYoPlayInstalled || !steamInstalled {
                    bottle.refreshProgramsAndPinsFromDisk()
                }
                if !steamInstalled {
                    refreshSteamInstalledState()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: HoYoPlayLaunch.launcherDidCloseNotification)) { _ in
                // The user may have associated a game inside HoYoPlay. Once
                // the launcher has fully closed, adopt that registry entry if
                // this bottle still has no game association.
                guard !hasGameAssociation else { return }
                bottle.refreshProgramsAndPinsFromDisk()
                refreshHoYoPlayInstalledState()
            }
            .task {
                await LauncherContent.refreshIfNeeded()
                hoYoPlayInfo = LauncherContent.hoyoPlay
                refreshHoYoPlayInstalledState()
                refreshSteamInstalledState()
            }
            .task(id: bottle.url) {
                guard bottle.isAvailable, !bottle.inFlight else { return }
                await Wine.prewarm(bottle: bottle)
            }
            .disabled(!bottle.isAvailable)
            .navigationTitle(bottle.settings.name)
            .sheet(isPresented: $showWinetricksSheet) {
                WinetricksView(bottle: bottle)
            }
            .onChange(of: bottle.settings) { oldValue, newValue in
                guard oldValue != newValue else { return }
                refreshHoYoPlayInstalledState()
                refreshSteamInstalledState()
                // Trigger a reload
                BottleVM.shared.bottles = BottleVM.shared.bottles
            }
            .onChange(of: bottle.programs) {
                refreshHoYoPlayInstalledState()
                refreshSteamInstalledState()
            }
            .navigationDestination(for: BottleStage.self) { stage in
                switch stage {
                case .config:
                    ConfigView(bottle: bottle)
                case .programs:
                    ProgramsView(
                        bottle: bottle, path: $path
                    )
                case .processes:
                    RunningProcessesView(bottle: bottle)
                case .keyMacros:
                    KeyMacroView(bottle: bottle)
                case .fpsUnlock:
                    FPSUnlockView(bottle: bottle)
                }
            }
            .navigationDestination(for: Program.self) { program in
                ProgramView(program: program)
            }
        }
    }

    private func sidebarLink(
        _ title: LocalizedStringKey,
        systemImage: String,
        stage: BottleStage
    ) -> some View {
        NavigationLink(value: stage) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .frame(width: 22, alignment: .center)
                Text(title)
                Spacer(minLength: 0)
            }
        }
    }

    private func refreshHoYoPlayInstalledState() {
        hoYoPlayInstalled = hoYoPlayInfo?.isInstalled(in: bottle) ?? false
    }

    @MainActor
    private func refreshSteamInstalledState() {
        steamInstalled = SteamInstall.isInstalled(in: bottle)
        if steamInstalled {
            SteamInstall.ensurePinned(in: bottle)
        }
    }

    private var hasGameAssociation: Bool {
        switch bottle.settings.gamePreset {
        case .hk4e:
            return bottle.settings.hk4eGameExecutableURL != nil
        case .nap:
            return bottle.settings.napGameExecutableURL != nil
        case .hkrpg:
            return bottle.settings.hkrpgGameExecutableURL != nil
        }
    }
}

/// Places the settings form in the space below the pin grid, with the top gap
/// to bottom gap ratio at 2:3. When the content is taller than the viewport,
/// the gaps collapse to zero and the enclosing scroll view takes over.
private struct BottleContentLayout: Layout {
    let minHeight: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let width = proposal.width ?? 0
        let gridHeight = subviews[0]
            .sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        let formHeight = subviews[1]
            .sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        let intrinsicHeight = gridHeight + formHeight
        let proposedHeight = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? 0
        return CGSize(
            width: width,
            height: max(intrinsicHeight, minHeight, proposedHeight)
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let width = bounds.width
        let gridSize = subviews[0]
            .sizeThatFits(ProposedViewSize(width: width, height: nil))
        let formSize = subviews[1]
            .sizeThatFits(ProposedViewSize(width: width, height: nil))
        let freeHeight = max(0, bounds.height - gridSize.height - formSize.height)
        let topGap = freeHeight * 2 / 5

        subviews[0].place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: width, height: gridSize.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + gridSize.height + topGap),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: width, height: formSize.height)
        )
    }
}
