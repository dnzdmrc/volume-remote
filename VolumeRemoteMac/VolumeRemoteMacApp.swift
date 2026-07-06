import SwiftUI
import Combine
import MultipeerConnectivity
import CryptoKit
import Security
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
    @Published var pinManager = PinManager()

    private let handler = CommandHandler()
    private let server = MacTransportServer()
    private let dispatcher: CommandDispatcher
    private var sessionToken: String?
    private var authenticatedPeer: MCPeerID?
    private var pendingNonce: [MCPeerID: Data] = [:]
    private var lastPairingActivity: [MCPeerID: Date] = [:]
    private var cancellables = Set<AnyCancellable>()

    init() {
        PermissionManager.requestAccessibility()
        dispatcher = CommandDispatcher(handler: handler)

        pinManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // MPC transport layer always accepts — auth happens at protocol level via PIN
        server.onPairingRequest = { _, respond in
            respond(true)
        }

        server.onPeerStateChange = { [weak self] peer, state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isConnected = !self.server.connectedPeers.isEmpty
                if state == .connected {
                    // Generate a fresh 32-byte nonce, store it, send pinChallenge
                    var nonceBytes = [UInt8](repeating: 0, count: 32)
                    _ = SecRandomCopyBytes(kSecRandomDefault, 32, &nonceBytes)
                    let nonce = Data(nonceBytes)
                    self.pendingNonce[peer] = nonce
                    self.lastPairingActivity[peer] = Date()
                    try? self.server.send(
                        RemoteEnvelope(payload: .pinChallenge(nonce: nonce, macID: MacIdentity.shared.macID), protocolVersion: RemoteEnvelope.currentVersion),
                        to: peer
                    )
                    // Pre-generate PIN and show panel immediately so it's visible
                    // before iOS presents the PIN entry screen.
                    // Closes automatically in completePairing (trusted) or on disconnect.
                    if !self.pinManager.isLocked && (self.pinManager.currentPIN == nil || self.pinManager.isExpired) {
                        _ = self.pinManager.generate()
                    }
                    PairingPanel.shared.show(pinManager: self.pinManager)
                    // Kick unauthenticated peers, but only once pairing has been idle
                    // for a full window (60 s PIN lifetime + 5 s grace). A peer that is
                    // still typing/submitting a PIN keeps the session alive — restarting
                    // the server mid-submit strands the iOS pairing sheet.
                    let kickPeer = peer
                    Task { @MainActor [weak self] in
                        while true {
                            try? await Task.sleep(nanoseconds: 65_000_000_000)
                            guard let self else { return }
                            guard self.authenticatedPeer != kickPeer else { return }
                            guard self.server.connectedPeers.contains(kickPeer) else { return }
                            guard PairingKickPolicy.shouldKick(
                                lastActivity: self.lastPairingActivity[kickPeer],
                                now: Date(),
                                idleWindow: 65
                            ) else { continue }
                            self.lastPairingActivity.removeValue(forKey: kickPeer)
                            self.server.stop()
                            self.server.start()
                            return
                        }
                    }
                } else if state == .notConnected {
                    self.pendingNonce.removeValue(forKey: peer)
                    self.lastPairingActivity.removeValue(forKey: peer)
                    PairingPanel.shared.close()
                    if peer == self.authenticatedPeer {
                        self.sessionToken = nil
                        self.authenticatedPeer = nil
                    }
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        try? await Task.sleep(nanoseconds: 300_000_000)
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
                await self.handleIncoming(envelope: envelope, from: peer)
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

    func unpairAll() {
        TrustedDeviceStore.shared.removeAll()
        pinManager.reset()
        PairingPanel.shared.close()
        sessionToken = nil
        authenticatedPeer = nil
        lastPairingActivity.removeAll()
        server.stop()
        server.start()
    }

    // MARK: - PIN handling

    private func handleIncoming(envelope: RemoteEnvelope, from peer: MCPeerID) async {
        if case .pinSubmit(let pin, let deviceID, let deviceName, let response) = envelope.payload {
            handlePinSubmit(pin: pin, deviceID: deviceID, deviceName: deviceName, response: response, peer: peer)
            return
        }
        await dispatch(envelope: envelope, from: peer)
    }

    private func handlePinSubmit(pin: String, deviceID: UUID, deviceName: String, response: Data, peer: MCPeerID) {
        lastPairingActivity[peer] = Date()
        if TrustedDeviceStore.shared.isTrusted(deviceID), pin.isEmpty {
            // Trusted device doing silent HMAC re-auth
            let storedSecret = TrustedDeviceStore.shared.device(for: deviceID)?.sharedSecret ?? Data()
            if !storedSecret.isEmpty, let nonce = pendingNonce[peer] {
                let key = SymmetricKey(data: storedSecret)
                if HMAC<SHA256>.isValidAuthenticationCode(response, authenticating: nonce, using: key) {
                    completePairing(peer: peer, deviceID: deviceID, deviceName: deviceName)
                } else {
                    // Secrets out of sync — tell iOS to drop its secret and re-pair with PIN
                    if pinManager.currentPIN == nil || pinManager.isExpired {
                        pinManager.displayDeviceName = deviceName
                        _ = pinManager.generate()
                    }
                    try? server.send(RemoteEnvelope(payload: .pinResyncRequired, protocolVersion: RemoteEnvelope.currentVersion), to: peer)
                    PairingPanel.shared.show(pinManager: pinManager)
                }
                return
            }
            // Empty secret (stale entry) — fall through to PIN path below
        }
        PairingPanel.shared.show(pinManager: pinManager)
        if pin.isEmpty {
            // Unrecognised device doing silent auth — generate/refresh PIN then tell iOS to resync
            if pinManager.currentPIN == nil || pinManager.isExpired {
                pinManager.displayDeviceName = deviceName
                _ = pinManager.generate()
            }
            try? server.send(
                RemoteEnvelope(payload: .pinResyncRequired, protocolVersion: RemoteEnvelope.currentVersion),
                to: peer
            )
        } else if pinManager.validate(pin) {
            TrustedDeviceStore.shared.add(TrustedDevice(deviceID: deviceID, deviceName: deviceName, pairedAt: Date()))
            completePairing(peer: peer, deviceID: deviceID, deviceName: deviceName)
        } else if pinManager.isLocked {
            try? server.send(RemoteEnvelope(payload: .pinLocked, protocolVersion: RemoteEnvelope.currentVersion), to: peer)
        } else {
            try? server.send(RemoteEnvelope(payload: .pinRejected(attemptsRemaining: pinManager.attemptsLeft), protocolVersion: RemoteEnvelope.currentVersion), to: peer)
        }
    }

    private func completePairing(peer: MCPeerID, deviceID: UUID, deviceName: String) {
        // Consume the challenge nonce — each nonce authenticates exactly once.
        // Leaving it in place would let the (already authenticated) peer replay
        // its pinSubmit and re-trigger pairing, invalidating the live session.
        pendingNonce.removeValue(forKey: peer)
        PairingPanel.shared.close()
        let token = UUID().uuidString
        sessionToken = token
        authenticatedPeer = peer
        let newSecret = SymmetricKey(size: .bits256)
        let secretData = newSecret.withUnsafeBytes { Data($0) }
        do {
            let mac = handler.getWiFiMACAddress()
            // Send macInfo FIRST so iOS has macID before saving TrustedMac
            try server.send(
                RemoteEnvelope(
                    payload: .macInfo(MacInfoPayload(wifiMACAddress: mac, macID: MacIdentity.shared.macID)),
                    protocolVersion: RemoteEnvelope.currentVersion
                ),
                to: peer
            )
            try server.send(
                RemoteEnvelope(payload: .pinAccepted(deviceSecret: secretData), protocolVersion: RemoteEnvelope.currentVersion),
                to: peer
            )
            try server.send(
                RemoteEnvelope(payload: .paired(sessionToken: token), protocolVersion: RemoteEnvelope.currentVersion),
                to: peer
            )
            TrustedDeviceStore.shared.updateSecret(secretData, for: deviceID)
            TrustedDeviceStore.shared.updateMAC(mac, for: deviceID)
        } catch {
            sessionToken = nil
            authenticatedPeer = nil
            server.stop()
            server.start()
        }
    }

    // MARK: - Command dispatch

    private func dispatch(envelope: RemoteEnvelope, from peer: MCPeerID) async {
        guard let token = sessionToken else { return }
        guard let presented = envelope.sessionToken else { return }
        // Compare digests, not strings — digest equality is fixed-length and timing-safe.
        guard SHA256.hash(data: Data(presented.utf8)) == SHA256.hash(data: Data(token.utf8)) else {
            let errPayload = RemoteEnvelope.Payload.error(RemoteError(commandId: envelope.id, message: "Unauthorized"))
            do {
                try server.send(RemoteEnvelope(id: envelope.id, payload: errPayload), to: peer)
            } catch {
                print("[VolumeRemote] failed to send Unauthorized error: \(error)")
            }
            return
        }
        guard case .command(let cmd) = envelope.payload else { return }
        guard let responsePayload = await dispatcher.dispatch(cmd, commandId: envelope.id, connectedPeerCount: server.connectedPeers.count) else { return }
        if case .volumeState(let state) = responsePayload { volumeState = state }
        do {
            try server.send(RemoteEnvelope(id: envelope.id, payload: responsePayload), to: peer)
        } catch {
            print("[VolumeRemote] response send failed: \(error)")
        }
    }
}
