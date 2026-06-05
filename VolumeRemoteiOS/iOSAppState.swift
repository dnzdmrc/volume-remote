import Combine
import MultipeerConnectivity
import VolumeRemoteShared
import VolumeRemoteViewModel

@MainActor
final class iOSAppState: ObservableObject {
    let controller: RemoteController
    let remoteVM: RemoteViewModel
    let settingsVM: SettingsViewModel
    let deckVM: DeckViewModel
    let trackpadVM: TrackpadViewModel
    private var lastConnectAttempt: Date = .distantPast
    private var keepaliveTask: Task<Void, Never>?
    private var isForegrounded: Bool = true
    private var phoneVolumeMonitor: PhoneVolumeMonitor?
    private var cancellables = Set<AnyCancellable>()
    private let bgAudio = BGAudioKeepalive()

    init() {
        let ctrl = RemoteController()
        controller = ctrl
        remoteVM = RemoteViewModel(remote: ctrl)
        settingsVM = SettingsViewModel(remote: ctrl)
        deckVM = DeckViewModel(remote: ctrl)
        trackpadVM = TrackpadViewModel(remote: ctrl)

        ctrl.client.onPeerDiscovered = { [weak self] _ in
            guard let self else { return }
            guard self.controller.client.connectedPeer == nil,
                  Date().timeIntervalSince(self.lastConnectAttempt) > 0.75 else { return }
            if let peer = self.controller.client.discoveredPeers.first {
                self.lastConnectAttempt = Date()
                self.controller.client.connect(to: peer)
            }
        }

        ctrl.client.onStateChange = { [weak self] _, state in
            guard let self else { return }
            if state == .notConnected {
                self.phoneVolumeMonitor?.stop()
                self.bgAudio.restoreSession()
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
            guard let self else { return }
            self.remoteVM.connectionOK = true
            if self.settingsVM.mirrorMode {
                self.phoneVolumeMonitor?.start()
            }
        }

        bgAudio.start()
        ctrl.client.startBrowsing()
        startKeepaliveLoop()
        remoteVM.onReconnect = { [weak self] in self?.probeOrReconnect() }

        trackpadVM.cursorSendSync = { [weak self] dx, dy in
            guard let self, let token = self.controller.sessionToken else { return }
            let envelope = RemoteEnvelope(payload: .command(.cursorMove(dx: dx, dy: dy)), sessionToken: token, protocolVersion: RemoteCommand.cursorMove(dx: 0, dy: 0).requiredProtocolVersion)
            try? self.controller.client.send(envelope, reliable: false)
        }

        phoneVolumeMonitor = PhoneVolumeMonitor { [weak self] newVolume in
            guard let self,
                  self.settingsVM.mirrorMode,
                  self.controller.client.connectedPeer != nil else { return }
            let level = Int((newVolume * 100).rounded())
            Task { try? await self.controller.volumeSet(level) }
        }

        settingsVM.$mirrorMode
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled && self.controller.client.connectedPeer != nil {
                    self.phoneVolumeMonitor?.start()
                } else {
                    self.phoneVolumeMonitor?.stop()
                    self.bgAudio.restoreSession()
                }
            }
            .store(in: &cancellables)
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
                    self.remoteVM.applyIfChanged(state)
                }
            }
        }
    }

    func setForegrounded(_ fg: Bool) {
        guard fg != isForegrounded else { return }
        isForegrounded = fg
        if fg {
            if controller.client.connectedPeer != nil && settingsVM.mirrorMode {
                phoneVolumeMonitor?.start()
            }
            probeOrReconnect()
        } else {
            phoneVolumeMonitor?.stop()
            bgAudio.restoreSession()
        }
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
                    self.remoteVM.applyIfChanged(state)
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
