import SwiftUI
import MultipeerConnectivity
import VolumeRemoteShared

@main
struct VolumeRemoteiOSApp: App {
    @StateObject private var appState = iOSAppState()

    var body: some Scene {
        WindowGroup {
            RemoteView(vm: appState.remoteVM)
                .onReceive(
                    NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
                ) { _ in
                    appState.setForegrounded(true)
                }
                .onReceive(
                    NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
                ) { _ in
                    appState.setForegrounded(false)
                }
        }
    }
}

@MainActor
final class iOSAppState: ObservableObject {
    let controller: RemoteController
    let remoteVM: RemoteViewModel
    private var lastConnectAttempt: Date = .distantPast
    private var keepaliveTask: Task<Void, Never>?
    private var isForegrounded: Bool = true

    init() {
        let ctrl = RemoteController()
        controller = ctrl
        remoteVM = RemoteViewModel(remote: ctrl)

        ctrl.client.onPeerDiscovered = { [weak self] _ in
            guard let self else { return }
            guard self.controller.client.connectedPeer == nil,
                  Date().timeIntervalSince(self.lastConnectAttempt) > 0.75 else { return }
            if let peer = self.controller.client.discoveredPeers.first {
                self.lastConnectAttempt = Date()
                self.controller.client.connect(to: peer)
            }
        }

        ctrl.client.onStateChange = { [weak self] state in
            guard let self else { return }
            if state == .connected {
                return
            } else if state == .notConnected {
                self.remoteVM.connectionOK = false
                self.controller.handleDisconnect()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    guard self.controller.client.connectedPeer == nil else { return }
                    self.controller.client.stopBrowsing()
                    self.controller.client.startBrowsing()
                }
            }
        }

        ctrl.onAuthenticated = { [weak self] in
            self?.remoteVM.connectionOK = true
        }

        ctrl.client.startBrowsing()
        startKeepaliveLoop()
        remoteVM.onReconnect = { [weak self] in self?.probeOrReconnect() }
    }

    // 4s foreground loop: doubles as volume sync + MPC keepalive.
    // Below MPC's ~60s idle timeout on Bluetooth.
    private func startKeepaliveLoop() {
        keepaliveTask?.cancel()
        keepaliveTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled else { return }
                guard let self, self.controller.client.connectedPeer != nil else { continue }
                if let state = try? await self.controller.volumeGet() {
                    if self.remoteVM.volume != state.volume || self.remoteVM.muted != state.muted {
                        self.remoteVM.volume = state.volume
                        self.remoteVM.muted  = state.muted
                    }
                }
            }
        }
    }

    func setForegrounded(_ fg: Bool) {
        guard fg != isForegrounded else { return }
        isForegrounded = fg
        if fg { probeOrReconnect() }
    }

    func probeOrReconnect() {
        if controller.client.connectedPeer == nil {
            controller.client.stopBrowsing()
            controller.client.startBrowsing()
            return
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.controller.ping()
                if let state = try? await self.controller.volumeGet() {
                    if self.remoteVM.volume != state.volume || self.remoteVM.muted != state.muted {
                        self.remoteVM.volume = state.volume
                        self.remoteVM.muted  = state.muted
                    }
                }
            } catch {
                self.remoteVM.connectionOK = false
                self.controller.handleDisconnect()
                self.controller.client.stopBrowsing()
                self.controller.client.startBrowsing()
            }
        }
    }
}
