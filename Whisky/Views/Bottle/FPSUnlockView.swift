//
//  FPSUnlockView.swift
//  Whisky
//

import AppKit
import SwiftUI
import WhiskyKit

struct FPSUnlockView: View {
    @ObservedObject var bottle: Bottle
    @State private var status: HK4eFPSUnlock.Status?
    @AppStorage("fpsUnlockRiskBannerHidden") private var riskBannerHidden = false

    private var helperAvailable: Bool {
        HK4eFPSUnlock.helperURL != nil
    }

    private var detectedGameURL: URL? {
        if let url = bottle.settings.hk4eGameExecutableURL {
            return url
        }
        return bottle.programs.first { program in
            let name = program.url.lastPathComponent.lowercased()
            return name == "genshinimpact.exe" || name == "yuanshen.exe"
        }?.url
    }

    private var gameInfo: HK4eGame.Info? {
        guard let detectedGameURL else { return nil }
        return HK4eGame.detect(bottle: bottle, executableURL: detectedGameURL)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { bottle.settings.hk4eFPSUnlockEnabled },
            set: { enabled in
                bottle.settings.hk4eFPSUnlockEnabled = enabled
                HK4eFPSUnlock.applyConfiguration(bottle: bottle)
                refreshStatus()
            }
        )
    }

    private var targetBinding: Binding<Int> {
        Binding(
            get: { bottle.settings.hk4eFPSUnlockTarget },
            set: { target in
                bottle.settings.hk4eFPSUnlockTarget = target
                HK4eFPSUnlock.writeConfig(bottle: bottle)
            }
        )
    }

    private var powerSaveBinding: Binding<Bool> {
        Binding(
            get: { bottle.settings.hk4eFPSUnlockPowerSave },
            set: { powerSave in
                bottle.settings.hk4eFPSUnlockPowerSave = powerSave
                HK4eFPSUnlock.writeConfig(bottle: bottle)
            }
        )
    }

    private var statusState: HK4eFPSUnlock.State {
        guard bottle.settings.hk4eFPSUnlockEnabled else { return .disabled }
        guard helperAvailable else { return .error }
        return status?.state ?? .waiting
    }

    private var statusText: String {
        if !helperAvailable {
            return String(localized: "fpsUnlock.status.error")
        }
        if !bottle.settings.hk4eFPSUnlockEnabled {
            return String(localized: "fpsUnlock.status.disabled")
        }

        switch statusState {
        case .disabled:
            return String(localized: "fpsUnlock.status.disabled")
        case .waiting:
            return String(localized: "fpsUnlock.status.waiting")
        case .attached:
            let fps = status?.currentFps ?? bottle.settings.hk4eFPSUnlockTarget
            return String(format: String(localized: "fpsUnlock.status.attached"), fps)
        case .restoring:
            return String(localized: "fpsUnlock.status.restoring")
        case .error:
            return String(localized: "fpsUnlock.status.error")
        case .gameExited:
            return String(localized: "fpsUnlock.status.gameExited")
        }
    }

    private var statusColor: Color {
        if !helperAvailable {
            return .red
        }
        guard bottle.settings.hk4eFPSUnlockEnabled else { return .secondary }
        switch statusState {
        case .attached:
            return .green
        case .error:
            return .red
        case .waiting, .restoring:
            return .orange
        case .disabled, .gameExited:
            return .secondary
        }
    }

    private var errorMessage: String? {
        if !helperAvailable {
            return String(localized: "fpsUnlock.error.helperMissing")
        }
        guard bottle.settings.hk4eFPSUnlockEnabled, statusState == .error else {
            return nil
        }
        if let message = status?.message, !message.isEmpty {
            return message
        }
        return String(localized: "fpsUnlock.error.unknown")
    }

    var body: some View {
        Form {
            if !riskBannerHidden {
                // The warning is a section header so it never gets wrapped in
                // the section's own card. A header is inset by 10 points on
                // each side; cancel that inset so the warning aligns exactly
                // with the cards below it.
                Section {
                    EmptyView()
                } header: {
                    riskBanner
                        .padding(.horizontal, -10)
                        .padding(.bottom, 26)
                }
            }

            Section("fpsUnlock.section.general") {
                Toggle("fpsUnlock.enabled", isOn: enabledBinding)
                LabeledContent("fpsUnlock.target") {
                    HStack(spacing: 6) {
                        TextField(
                            "fpsUnlock.target",
                            value: targetBinding,
                            formatter: NumberFormatter()
                        )
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 72)
                        Text("FPS")
                            .foregroundStyle(.secondary)
                    }
                }
                Toggle("fpsUnlock.powerSave", isOn: powerSaveBinding)
                Text("fpsUnlock.powerSave.detail")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("fpsUnlock.note")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("fpsUnlock.section.status") {
                LabeledContent("fpsUnlock.game") {
                    if let gameInfo {
                        Text(gameInfo.executableName ?? detectedGameURL?.lastPathComponent ?? "—")
                    } else {
                        Text("fpsUnlock.game.notDetected")
                    }
                }
                if let gameInfo {
                    LabeledContent("fpsUnlock.region") {
                        Text(gameInfo.region == .cn
                             ? String(localized: "fpsUnlock.region.cn")
                             : String(localized: "fpsUnlock.region.os"))
                    }
                }
                LabeledContent("fpsUnlock.status") {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                        Text(statusText)
                    }
                }
                if let message = errorMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !helperAvailable {
                    Text("fpsUnlock.error.helperMissing.detail")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .defaultScrollAnchor(.top)
        .bottomBar {
            HStack {
                Spacer()
                Button("fpsUnlock.openLog") {
                    openLog()
                }
            }
            .padding()
        }
        .navigationTitle("fpsUnlock.title")
        .task {
            await monitorStatus()
        }
        .onAppear {
            // This covers the case where the game was already running when
            // Whisky was restarted. If the game is not running yet, the helper
            // will be started by the normal launch path instead.
            HK4eFPSUnlock.applyConfiguration(bottle: bottle)
            refreshStatus()
        }
    }

    private var riskBanner: some View {
        ZStack(alignment: .topTrailing) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.orange)
                    .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 4) {
                    Text("fpsUnlock.risk.title")
                        .font(.headline)
                    Text("fpsUnlock.risk.detail")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 24)
            }

            Button {
                withAnimation(.whiskyDefault) {
                    riskBannerHidden = true
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .offset(x: 7, y: -7)
            .help(Text("fpsUnlock.risk.hide"))
            .accessibilityLabel(Text("fpsUnlock.risk.hide"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.11))
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func monitorStatus() async {
        while !Task.isCancelled {
            status = HK4eFPSUnlock.readStatus(bottle: bottle)
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    private func refreshStatus() {
        status = HK4eFPSUnlock.readStatus(bottle: bottle)
    }

    private func openLog() {
        let log = HK4eFPSUnlock.logURL(bottle: bottle)
        if FileManager.default.fileExists(atPath: log.path(percentEncoded: false)) {
            NSWorkspace.shared.open(log)
        } else {
            NSWorkspace.shared.open(log.deletingLastPathComponent())
        }
    }
}
