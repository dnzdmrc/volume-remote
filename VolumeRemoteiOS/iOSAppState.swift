import Combine
import CoreFoundation
import MultipeerConnectivity
import VolumeRemoteShared
import VolumeRemoteViewModel
import WidgetKit

@MainActor
final class iOSAppState: ObservableObject {
    enum PairingState: Equatable {
        case idle
        case pinRequired(macName: String)
        case pinRejected(macName: String, attemptsRemaining: Int)
        case pinLocked(macName: String)
        case pinTimeout(macName: String)
        case paired
    }

    @Published var pairingState: PairingState = .idle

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
                self.controller.currentPeerDisplayName = peer.displayName
                self.controller.client.connect(to: peer)
            }
        }

        ctrl.client.onStateChange = { [weak self] _, state in
            guard let self else { return }
            if state == .notConnected {
                self.pairingState = .idle
                self.phoneVolumeMonitor?.stop()
                self.remoteVM.connectionOK = false
                self.remoteVM.refreshStoredMACAddress()
                self.controller.handleDisconnect()
                self.trackpadVM.clearQueue()
                WidgetStateWriter.write(SharedState(
                    volume: self.remoteVM.volume,
                    muted: self.remoteVM.muted,
                    connectionState: .disconnected,
                    isPlaying: self.remoteVM.isPlaying,
                    deviceName: "Mac"
                ))
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    guard self.controller.client.connectedPeer == nil else { return }
                    self.controller.client.stopBrowsing()
                    self.controller.client.startBrowsing()
                }
            }
        }

        ctrl.onAuthenticated = { [weak self] in
            guard let self else { return }
            self.pairingState = .paired
            self.remoteVM.connectionOK = true
            self.remoteVM.refreshStoredMACAddress()
            if self.settingsVM.mirrorMode {
                self.phoneVolumeMonitor?.start()
            }
            // Drain commands queued while the app was suspended.
            self.drainWidgetCommands()
        }

        ctrl.onPinRequired = { [weak self] macName in
            guard let self else { return }
            guard self.controller.sessionToken == nil, self.pairingState != .paired else { return }
            self.pairingState = .pinRequired(macName: macName)
        }

        ctrl.onPinAccepted = { [weak self] in
            // .paired is set when .paired envelope arrives (onAuthenticated)
            // but we clear any blocking UI state immediately
            self?.pairingState = .paired
        }

        ctrl.onPinRejected = { [weak self] macName, attempts in
            guard let self else { return }
            guard self.controller.sessionToken == nil, self.pairingState != .paired else { return }
            self.pairingState = .pinRejected(macName: macName, attemptsRemaining: attempts)
        }

        ctrl.onPinLocked = { [weak self] macName in
            guard let self else { return }
            guard self.controller.sessionToken == nil, self.pairingState != .paired else { return }
            self.pairingState = .pinLocked(macName: macName)
        }

        ctrl.onPinResponseTimeout = { [weak self] macName in
            guard let self else { return }
            guard self.controller.sessionToken == nil, self.pairingState != .paired else { return }
            self.pairingState = .pinTimeout(macName: macName)
        }

        ctrl.client.startBrowsing()
        startKeepaliveLoop()
        remoteVM.onReconnect = { [weak self] in self?.probeOrReconnect() }
        remoteVM.resolveStoredMACAddress = { [weak ctrl] in
            // Resolve only by matched identity — no arbitrary fallback. An
            // unmatched display name must return nil so the caller surfaces an
            // error/hint rather than silently waking the wrong Mac.
            let name = ctrl?.currentPeerDisplayName ?? ""
            guard let entry = PairingManager.shared.trustedMac(forDisplayName: name) else { return nil }
            return PairingManager.shared.macAddress(for: entry.macID)
        }
        remoteVM.refreshStoredMACAddress()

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
                }
            }
            .store(in: &cancellables)

        registerWidgetCommandObservers()
    }

    // MARK: — Widget command drain

    // Trampoline token — holds a weak ref to iOSAppState so the Darwin callback
    // closure does not extend the object's lifetime. Stored in darwinTokens so
    // deinit can unregister each one.
    private final class DarwinObserverToken {
        weak var state: iOSAppState?
        let notificationName: CFNotificationName
        init(state: iOSAppState, notificationName: CFNotificationName) {
            self.state = state
            self.notificationName = notificationName
        }
    }

    private var darwinTokens: [DarwinObserverToken] = []

    deinit {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for token in darwinTokens {
            CFNotificationCenterRemoveObserver(
                center, Unmanaged.passUnretained(token).toOpaque(), token.notificationName, nil
            )
        }
    }

    private func registerWidgetCommandObservers() {
        let names = ["volumeUp", "volumeDown", "mute", "play", "stop", "prev", "next"]
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for name in names {
            // CFNotificationCenterAddObserver takes CFString;
            // CFNotificationCenterRemoveObserver takes CFNotificationName.
            let cfName = "com.volumeremote.cmd.\(name)" as CFString
            let notifName = CFNotificationName(cfName)
            let token = DarwinObserverToken(state: self, notificationName: notifName)
            darwinTokens.append(token)
            CFNotificationCenterAddObserver(
                center, Unmanaged.passUnretained(token).toOpaque(),
                { _, observer, _, _, _ in
                    guard let ptr = observer else { return }
                    // The token holds a weak ref — safe if iOSAppState was deallocated.
                    let token = Unmanaged<DarwinObserverToken>.fromOpaque(ptr).takeUnretainedValue()
                    guard let state = token.state else { return }
                    Task { @MainActor in state.drainWidgetCommands() }
                },
                cfName, nil, .deliverImmediately
            )
        }
    }

    private func drainWidgetCommands() {
        guard controller.client.connectedPeer != nil,
              controller.sessionToken != nil else { return }
        let commands = PendingCommandStore.drain()
        guard !commands.isEmpty else { return }
        Task {
            var failed: [RemoteCommand] = []
            for cmd in commands {
                do {
                    try await controller.execute(cmd)
                } catch let e as RemoteControllerError {
                    switch e {
                    case .disconnected, .timedOut, .cancelled:
                        failed.append(cmd)
                    default:
                        break
                    }
                } catch {
                    failed.append(cmd)
                }
            }
            if !failed.isEmpty {
                for cmd in failed { PendingCommandStore.append(cmd) }
            }
        }
    }

    // 4s foreground loop: doubles as volume sync + MPC keepalive.
    // Below MPC's ~60s idle timeout on Bluetooth.
    private func startKeepaliveLoop() {
        keepaliveTask?.cancel()
        keepaliveTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled else { return }
                // Separate guards: if self is gone the task must end, not spin forever.
                // The strong ref taken here is scoped to this iteration — released
                // before the next sleep, so the loop never keeps self alive.
                guard let self else { return }
                guard self.controller.client.connectedPeer != nil else { continue }
                if let state = try? await self.controller.volumeGet() {
                    self.applyStateAndUpdateWidget(state)
                }
            }
        }
    }

    private func applyStateAndUpdateWidget(_ state: VolumeState) {
        remoteVM.applyIfChanged(state)
        let peer = controller.client.connectedPeer
        let shared = SharedState(
            volume: state.volume,
            muted: state.muted,
            connectionState: peer != nil ? .connected : .disconnected,
            isPlaying: state.isPlaying,
            deviceName: peer?.displayName ?? "Mac"
        )
        WidgetStateWriter.write(shared)
    }

    func setForegrounded(_ fg: Bool) {
        guard fg != isForegrounded else { return }
        isForegrounded = fg
        if fg {
            if controller.client.connectedPeer != nil && settingsVM.mirrorMode {
                phoneVolumeMonitor?.start()
            }
            probeOrReconnect()
            drainWidgetCommands()
        } else {
            phoneVolumeMonitor?.stop()
        }
    }

    var needsPairingUI: Bool {
        switch pairingState {
        case .pinRequired, .pinRejected, .pinLocked, .pinTimeout: return true
        default: return false
        }
    }

    func submitPIN(_ pin: String) {
        controller.submitPIN(pin)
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
                    self.applyStateAndUpdateWidget(state)
                }
            } catch {
                self.remoteVM.connectionOK = false
                self.controller.handleDisconnect()
                self.trackpadVM.clearQueue()
                WidgetStateWriter.write(SharedState(
                    volume: self.remoteVM.volume,
                    muted: self.remoteVM.muted,
                    connectionState: .disconnected,
                    isPlaying: self.remoteVM.isPlaying,
                    deviceName: "Mac"
                ))
                self.controller.client.stopBrowsing()
                self.controller.client.startBrowsing()
            }
        }
    }
}
