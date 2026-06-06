import SwiftUI
import ServiceManagement

struct MenuBarView: View {
    @EnvironmentObject var appState: AppState
    @AppStorage("startAtLogin") private var startAtLogin: Bool = false
    @State private var isRollingBack = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: appState.volumeState.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .foregroundColor(appState.volumeState.muted ? .red : .primary)
            Text(appState.volumeState.muted
                 ? "Muted"
                 : "Volume \(appState.volumeState.volume)%")
            .font(.system(size: 13, weight: .medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)

        Divider()

        HStack(spacing: 6) {
            Circle()
                .fill(appState.isConnected ? Color.green : Color.secondary)
                .frame(width: 7, height: 7)
            Text(appState.isConnected ? "iPhone connected" : "Not connected")
                .foregroundColor(.secondary)
                .font(.system(size: 12))
        }
        .padding(.horizontal, 8)

        Divider()

        pinSection

        Divider()

        Toggle("Start at Login", isOn: $startAtLogin)
            .onChange(of: startAtLogin) { _, newValue in
                guard !isRollingBack else { isRollingBack = false; return }
                setLoginItem(enabled: newValue)
            }

        Button("Unpair All Devices") {
            appState.unpairAll()
        }

        Divider()

        Button("Quit Volume Remote") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    @ViewBuilder
    private var pinSection: some View {
        if appState.pinManager.isLocked {
            Button("PIN Locked — Tap to Reset") {
                appState.pinManager.reset()
            }
            .foregroundColor(.orange)
        } else if let pin = appState.pinManager.currentPIN, !appState.pinManager.isExpired {
            HStack(spacing: 6) {
                Image(systemName: "key.fill")
                    .foregroundColor(.yellow)
                Text("PIN: \(pin)")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(.primary)
            }
            .padding(.horizontal, 8)
        } else {
            Button("Generate Pairing PIN") {
                _ = appState.pinManager.generate()
            }
        }
    }

    private func setLoginItem(enabled: Bool) {
        if #available(macOS 13.0, *) {
            let service = SMAppService.mainApp
            do {
                try enabled ? service.register() : service.unregister()
            } catch {
                isRollingBack = true
                startAtLogin = !enabled
            }
        }
    }
}
