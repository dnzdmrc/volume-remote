import SwiftUI
import ServiceManagement
import MultipeerConnectivity
import VolumeRemoteShared
import VolumeRemoteTransport

@main
struct VolumeRemoteMacApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
        } label: {
            Label("Volume Remote", systemImage: appState.isConnected
                  ? "speaker.wave.2.fill" : "speaker.wave.2")
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var volumeState: VolumeState = VolumeState(volume: 50, muted: false)
    @Published var isConnected: Bool = false

    private let handler = CommandHandler()
    private let server = MacTransportServer()
    private var pendingPairingToken: String?
    // Kept in memory only — every restart requires re-pairing.
    // Intentional: no persistent state, no stale credentials, no Keychain permission prompt.
    private var sessionToken: String?
    private var authenticatedPeer: MCPeerID?

    init() {
        server.onPairingRequest = { [weak self] peer, respond in
            guard let self else { respond(false); return }
            Task { @MainActor [weak self] in
                guard let self else { respond(false); return }
                NSApplication.shared.activate(ignoringOtherApps: true)
                let alert = NSAlert()
                alert.messageText = "Allow \"\(peer.displayName)\" to control this Mac's volume?"
                alert.informativeText = "The device will be able to adjust volume and control media playback."
                alert.addButton(withTitle: "Allow")
                alert.addButton(withTitle: "Deny")
                let accepted = alert.runModal() == .alertFirstButtonReturn
                if accepted {
                    self.pendingPairingToken = UUID().uuidString
                }
                respond(accepted)
            }
        }

        server.onPeerStateChange = { [weak self] peer, state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isConnected = !self.server.connectedPeers.isEmpty
                if state == .connected, let token = self.pendingPairingToken {
                    do {
                        try self.server.send(RemoteEnvelope(payload: .paired(sessionToken: token)), to: peer)
                        self.sessionToken = token
                        self.pendingPairingToken = nil
                        self.authenticatedPeer = peer
                    } catch {
                        self.sessionToken = nil
                        self.pendingPairingToken = nil
                        self.authenticatedPeer = nil
                        self.server.stop()
                        self.server.start()
                    }
                } else if state == .notConnected {
                    if peer == self.authenticatedPeer {
                        self.sessionToken = nil
                        self.pendingPairingToken = nil
                        self.authenticatedPeer = nil
                    }
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        try? await Task.sleep(nanoseconds: 300_000_000) // 300 ms — avoids tight restart loop on flapping connections
                        guard self.server.connectedPeers.isEmpty else { return }
                        self.server.stop()
                        self.server.start()
                    }
                }
            }
        }

        server.onCommand = { [weak self] envelope, peer in
            guard let self else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.dispatch(envelope: envelope, from: peer)
            }
        }

        server.start()
        refreshVolume()
    }

    func refreshVolume() {
        Task { @MainActor in
            if let state = try? await self.handler.getVolumeState() {
                self.volumeState = state
            }
        }
    }

    private func dispatch(envelope: RemoteEnvelope, from peer: MCPeerID) async {
        // Not paired yet — silent drop (don't reveal the app is reachable)
        guard let token = sessionToken else { return }
        // No token provided — silent drop (backward compat + no info leak)
        guard envelope.sessionToken != nil else { return }
        // Paired but wrong token — fast failure so iOS doesn't wait 8 s for timeout
        guard envelope.sessionToken == token else {
            let errPayload = RemoteEnvelope.Payload.error(RemoteError(commandId: envelope.id, message: "Unauthorized"))
            do {
                try server.send(RemoteEnvelope(id: envelope.id, payload: errPayload), to: peer)
            } catch {
                print("[VolumeRemote] failed to send Unauthorized error: \(error)")
            }
            return
        }
        guard case .command(let cmd) = envelope.payload else { return }
        let responsePayload: RemoteEnvelope.Payload
        do {
            switch cmd {
            case .volumeGet:
                let state = try await handler.getVolumeState()
                volumeState = state
                responsePayload = .volumeState(state)
            case .volumeSet(let value):
                let state = try await handler.setVolume(value)
                volumeState = state
                responsePayload = .volumeState(state)
            case .volumeAdjust(let delta):
                let state = try await handler.adjustVolume(delta: delta)
                volumeState = state
                responsePayload = .volumeState(state)
            case .volumeToggleMute:
                let state = try await handler.toggleMute()
                volumeState = state
                responsePayload = .volumeState(state)
            case .mediaPlay:
                try handler.mediaPlay()
                responsePayload = .ack(CommandAck(commandId: envelope.id, success: true))
            case .mediaPause:
                try handler.mediaPause()
                responsePayload = .ack(CommandAck(commandId: envelope.id, success: true))
            case .mediaTogglePlayPause:
                try handler.mediaTogglePlayPause()
                responsePayload = .ack(CommandAck(commandId: envelope.id, success: true))
            case .ping:
                responsePayload = .ack(CommandAck(commandId: envelope.id, success: true))
            }
        } catch {
            responsePayload = .error(RemoteError(commandId: envelope.id, message: error.localizedDescription))
        }
        do {
            try server.send(RemoteEnvelope(id: envelope.id, payload: responsePayload), to: peer)
        } catch {
            print("[VolumeRemote] response send failed: \(error)")
        }
    }
}

struct MenuBarView: View {
    @EnvironmentObject var appState: AppState
    @AppStorage("startAtLogin") private var startAtLogin: Bool = false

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

        Toggle("Start at Login", isOn: $startAtLogin)
            .onChange(of: startAtLogin) { _, newValue in
                setLoginItem(enabled: newValue)
            }

        Divider()

        Button("Quit Volume Remote") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    private func setLoginItem(enabled: Bool) {
        if #available(macOS 13.0, *) {
            let service = SMAppService.mainApp
            try? enabled ? service.register() : service.unregister()
        }
    }
}
