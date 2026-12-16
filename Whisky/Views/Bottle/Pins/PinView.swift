//
//  PinView.swift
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

import SwiftUI
import WhiskyKit

/// Finder icon-view metrics used by the pinned-program grid.
///
/// Measured from Finder's Applications icon view at the same scale as the app:
/// 52 pt of visible artwork inside a 64 pt slot, a 113 pt cell pitch, a 116 pt
/// row pitch, and a 12 pt label with a 15 pt visible icon-to-label gap.
enum PinLayout {
    static let iconSize: CGFloat = 64
    static let iconContentSize: CGFloat = 52
    /// Visible artwork inside a template-rendered icon: the AppIconTemplate
    /// canvas is 1024 pt with a 64 pt inset on each side, so the 896 pt icon
    /// occupies 56 pt of the 64 pt slot.
    static let iconArtworkSize: CGFloat = iconSize * 896 / 1024
    static let cellWidth: CGFloat = 113
    static let cellHeight: CGFloat = 108
    static let labelWidth: CGFloat = 109
    static let rowSpacing: CGFloat = 8
    static let iconLabelSpacing: CGFloat = 7
    static let labelFont: Font = .system(size: 12)
}

/// Resolves the icon shown for a program in the main-window grid and the
/// Installed Programs list. Installed programs use the icon embedded in their
/// executable, matching the shortcut icon the installer creates on the Windows
/// desktop; bundled assets are only used by the pre-install action pins.
enum ProgramIcon {
    static func image(for program: Program) -> Image? {
        guard let icon = program.peFile?.bestIcon() else { return nil }
        let templated = AppIconTemplate.templated(icon) ?? icon
        return Image(nsImage: templated)
    }
}

struct ProgramIconView: View {
    @ObservedObject var program: Program
    var size: CGFloat
    @State private var image: Image?

    var body: some View {
        ZStack {
            Group {
                if let image {
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    Color.clear
                }
            }
            .frame(width: size, height: size)

            if program.isPreparingGameMode {
                GameModePreparationOverlay(size: size)
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            if program.gameModeEnabled {
                Image(systemName: "gamecontroller.circle.fill")
                    .resizable()
                    .foregroundStyle(.white, Color.accentColor)
                    .frame(width: min(18, max(10, size * 0.32)),
                           height: min(18, max(10, size * 0.32)))
                    .allowsHitTesting(false)
            }
        }
        .task {
            let program = self.program
            image = await Task.detached {
                ProgramIcon.image(for: program)
            }.value
        }
    }
}

/// Shows the standard install ring only if Game Mode preparation is still
/// running after a short delay, so quick cached refreshes do not flicker.
struct GameModePreparationOverlay: View {
    let size: CGFloat
    @State private var isPresented = false

    var body: some View {
        Group {
            if isPresented {
                IOSInstallOverlay(
                    progress: nil,
                    isRevealing: false,
                    isIndeterminate: true,
                    cornerRadius: min(10, size / 5)
                )
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.12)) {
                isPresented = true
            }
        }
    }
}

struct PinView: View {
    @ObservedObject var bottle: Bottle
    @ObservedObject var program: Program
    @State var pin: PinnedProgram
    @Binding var path: NavigationPath

    @State private var image: Image?
    @State private var showRenameSheet = false
    @State private var name: String = ""
    @State private var opening: Bool = false

    private var isStarting: Bool {
        program.isStarting
    }

    var body: some View {
        VStack(spacing: PinLayout.iconLabelSpacing) {
            ZStack {
                Group {
                    if let image = image {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            // Windows icons already reserve the template
                            // inset, so they use the full 64 pt slot.
                            .frame(
                                width: PinLayout.iconSize,
                                height: PinLayout.iconSize
                            )
                    } else {
                        Image(systemName: "app.dashed")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(
                                width: PinLayout.iconContentSize,
                                height: PinLayout.iconContentSize
                            )
                    }
                }
                .scaleEffect(opening ? 1.8 : 1)
                .opacity(opening ? 0 : 1)

                if program.isPreparingGameMode {
                    GameModePreparationOverlay(size: PinLayout.iconContentSize)
                } else if isStarting {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13)
                            .fill(.black.opacity(0.18))
                        RoundedRectangle(cornerRadius: 13)
                            .fill(.ultraThinMaterial.opacity(0.78))
                        ProgressView()
                            .controlSize(.large)
                            .scaleEffect(1.2)
                    }
                    .frame(width: PinLayout.iconContentSize, height: PinLayout.iconContentSize)
                }
            }
            .frame(width: PinLayout.iconSize, height: PinLayout.iconSize)
            .overlay(alignment: .topTrailing) {
                if program.gameModeEnabled {
                    Image(systemName: "gamecontroller.circle.fill")
                        .resizable()
                        .foregroundStyle(.white, Color.accentColor)
                        .frame(width: 20, height: 20)
                        .padding(2)
                        .allowsHitTesting(false)
                        .help(String(localized: "program.gameMode.enabled"))
                }
            }
            Text(name)
                .font(PinLayout.labelFont)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: PinLayout.labelWidth)
                .help(name)
        }
        .frame(width: PinLayout.cellWidth, height: PinLayout.cellHeight, alignment: .top)
        .contextMenu {
            ProgramMenuView(program: program, path: $path)

            Button("button.rename", systemImage: "pencil.line") {
                showRenameSheet.toggle()
            }
            .labelStyle(.titleAndIcon)
            Button("button.showInFinder", systemImage: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([program.url])
            }
            .labelStyle(.titleAndIcon)
        }
        .onTapGesture(count: 2) {
            guard !program.isLaunching else { return }
            runProgram()
        }
        .allowsHitTesting(!program.isLaunching)
        .sheet(isPresented: $showRenameSheet) {
            RenameView("rename.pin.title", name: name) { newName in
                name = newName
            }
        }
        .task {
            name = pin.name
            let program = self.program
            let task = Task.detached {
                ProgramIcon.image(for: program)
            }
            self.image = await task.value
        }
        .onChange(of: name) {
            guard let currentURL = pin.url,
                  let index = bottle.settings.pins.firstIndex(where: { pin in
                      guard let pinURL = pin.url else { return false }
                      return pinURL.isSameFile(as: currentURL)
                  }) else {
                return
            }
            bottle.settings.pins[index].name = name
        }
        .onChange(of: program.isStarting) { _, newValue in
            if !newValue {
                opening = false
            }
        }
    }

    func runProgram() {
        guard !opening else { return }
        withAnimation(.easeIn(duration: 0.25)) {
            opening = true
        }

        program.run()
    }
}
