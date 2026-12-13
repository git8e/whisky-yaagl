//
//  FPSUnlockView.swift
//  Whisky
//

import AppKit
import SwiftUI
import WhiskyKit

struct FPSUnlockView: View {
    private static let presetTargets = [30, 60, 90, 120, 144, 165, 240]

    @ObservedObject var bottle: Bottle
    @State private var status: HK4eFPSUnlock.Status?
    @AppStorage("fpsUnlockRiskBannerHidden") private var riskBannerHidden = false

    init(bottle: Bottle) {
        self.bottle = bottle
        _status = State(initialValue: nil)
    }

    private var helperAvailable: Bool {
        HK4eFPSUnlock.supportsInProcess(bottle: bottle) || HK4eFPSUnlock.helperURL != nil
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

    private var powerSaveBinding: Binding<Bool> {
        Binding(
            get: { bottle.settings.hk4eFPSUnlockPowerSave },
            set: { powerSave in
                bottle.settings.hk4eFPSUnlockPowerSave = powerSave
                HK4eFPSUnlock.writeConfig(bottle: bottle)
            }
        )
    }

    private var targetBinding: Binding<Int> {
        Binding(
            get: { bottle.settings.hk4eFPSUnlockTarget },
            set: { value in
                let clamped = min(max(value, 30), 240)
                guard clamped != bottle.settings.hk4eFPSUnlockTarget else { return }
                bottle.settings.hk4eFPSUnlockTarget = clamped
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
                    FPSComboBox(
                        target: targetBinding,
                        presets: Self.presetTargets,
                        range: 30...240
                    )
                    .frame(width: 112)
                }

                Toggle("fpsUnlock.powerSave", isOn: powerSaveBinding)
                Text("fpsUnlock.powerSave.detail")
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

private struct FPSComboBox: NSViewRepresentable {
    @Binding var target: Int
    let presets: [Int]
    let range: ClosedRange<Int>

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSComboBox {
        let combo = NSComboBox()
        combo.usesDataSource = false
        combo.isEditable = true
        combo.completes = false
        combo.hasVerticalScroller = true
        combo.numberOfVisibleItems = presets.count
        combo.addItems(withObjectValues: presets.map { "\($0) FPS" })
        combo.stringValue = "\(target) FPS"
        combo.font = .systemFont(ofSize: NSFont.systemFontSize)
        combo.controlSize = .regular
        combo.delegate = context.coordinator
        combo.target = context.coordinator
        combo.action = #selector(Coordinator.commitAction(_:))
        return combo
    }

    func updateNSView(_ combo: NSComboBox, context: Context) {
        context.coordinator.parent = self
        guard !context.coordinator.isEditing else { return }
        let text = "\(target) FPS"
        if combo.stringValue != text {
            combo.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSComboBoxDelegate {
        var parent: FPSComboBox
        var isEditing = false

        init(_ parent: FPSComboBox) {
            self.parent = parent
        }

        @objc func commitAction(_ sender: NSComboBox) {
            commit(sender)
        }

        func comboBoxSelectionDidChange(_ notification: Notification) {
            guard let combo = notification.object as? NSComboBox else { return }
            if let selected = combo.objectValueOfSelectedItem as? String {
                combo.stringValue = selected
            }
            commit(combo)
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            isEditing = true
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            isEditing = false
            guard let combo = obj.object as? NSComboBox else { return }
            commit(combo)
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            guard let combo = control as? NSComboBox else { return false }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                commit(combo)
                control.window?.makeFirstResponder(nil)
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                combo.stringValue = "\(parent.target) FPS"
                control.window?.makeFirstResponder(nil)
                return true
            }
            return false
        }

        private func commit(_ combo: NSComboBox) {
            let trimmed = combo.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = trimmed.prefix { $0.isNumber }
            guard let value = Int(digits) else {
                combo.stringValue = "\(parent.target) FPS"
                return
            }

            let clamped = min(max(value, parent.range.lowerBound), parent.range.upperBound)
            combo.stringValue = "\(clamped) FPS"
            if parent.target != clamped {
                parent.target = clamped
            }
        }
    }
}
