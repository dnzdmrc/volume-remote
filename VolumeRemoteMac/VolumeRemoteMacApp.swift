import SwiftUI
import Combine
import MultipeerConnectivity
import os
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
    @Published var pinManager: PinManager

    private let log = Logger(subsystem: "com.volumeremote", category: "MacApp")
    private let services: CommandServices
    private let server = MacTransportServer()
    private let dispatcher: CommandDispatcher
    private let pairing: PairingCoordinator<MCPeerID>
    private var cancellables = Set<AnyCancellable>()

    init() {
        PermissionManager.requestAccessibility()
        // Build via a local: reading self.pinManager here would touch self
        // before all stored properties (pairing) are initialized.
        let pin = PinManager()
        pinManager = pin
        let svc = CommandServices(
            audio: CoreAudioController(),
            media: MediaRemoteController(),
            input: CGEventInjector(),
            apps: WorkspaceApplicationManager(),
            diagnostics: SystemDiagnostics(),
            network: WiFiIdentity(),
            display: DisplayWaker()
        )
        services = svc
        dispatcher = CommandDispatcher(services: svc)
        pairing = PairingCoordinator(pinManager: pin, store: TrustedDeviceStore.shared)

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
                    let challenge = self.pairing.peerConnected(peer, macID: MacIdentity.shared.macID)
                    do {
                        try self.server.send(RemoteEnvelope(payload: challenge), to: peer)
                    } catch {
                        self.log.error("challenge send failed for peer \(peer.displayName): \(error)")
                        self.pairing.peerDisconnected(peer)
                    }
                    // Pre-generate PIN and show panel immediately so it's visible
                    // before iOS presents the PIN entry screen.
                    // Closes automatically on pairing success (trusted) or on disconnect.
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
                            guard !self.pairing.isAuthenticated(kickPeer) else { return }
                            guard self.server.connectedPeers.contains(kickPeer) else { return }
                            guard self.pairing.shouldKick(kickPeer, idleWindow: 65) else { continue }
                            self.pairing.clearActivity(for: kickPeer)
                            self.server.restart()
                            return
                        }
                    }
                } else if state == .notConnected {
                    self.pairing.peerDisconnected(peer)
                    PairingPanel.shared.close()
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        guard self.server.connectedPeers.isEmpty else { return }
                        self.server.restart(after: 0)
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
            if let state = try? await self.services.audio.getVolumeState() {
                self.volumeState = state
            }
        }
    }

    func unpairAll() {
        TrustedDeviceStore.shared.removeAll()
        pairing.reset()
        PairingPanel.shared.close()
        server.restart()
    }

    // MARK: - PIN handling

    private func handleIncoming(envelope: RemoteEnvelope, from peer: MCPeerID) async {
        if case .pinSubmit(let pin, let deviceID, let deviceName, let response) = envelope.payload {
            let effects = pairing.handlePinSubmit(
                pin: pin, deviceID: deviceID, deviceName: deviceName, response: response, peer: peer
            )
            apply(effects, peer: peer)
            return
        }
        await dispatch(envelope: envelope, from: peer)
    }

    private func apply(_ effects: [PairingEffect], peer: MCPeerID) {
        for effect in effects {
            switch effect {
            case .send(let payload):
                do {
                    try server.send(RemoteEnvelope(payload: payload), to: peer)
                } catch {
                    log.error("pairing send failed (\(String(describing: payload))): \(error)")
                    pairing.invalidateSession()
                }
            case .showPinPanel:
                PairingPanel.shared.show(pinManager: pinManager)
            case .closePinPanel:
                PairingPanel.shared.close()
            case .established(let deviceID, _, let sessionToken, let sharedSecret, let serverProof):
                finishPairing(peer: peer, deviceID: deviceID, sessionToken: sessionToken, sharedSecret: sharedSecret, serverProof: serverProof)
            }
        }
    }

    /// Host half of pairing completion: the ordered macInfo → pinAccepted →
    /// paired sends and the Keychain persistence the coordinator can't do.
    private func finishPairing(peer: MCPeerID, deviceID: UUID, sessionToken: String, sharedSecret: Data, serverProof: Data) {
        do {
            let mac = services.network.getWiFiMACAddress()
            // Send macInfo FIRST so iOS has macID before saving TrustedMac.
            try server.send(
                RemoteEnvelope(payload: .macInfo(MacInfoPayload(wifiMACAddress: mac, macID: MacIdentity.shared.macID))),
                to: peer
            )
            try server.send(
                RemoteEnvelope(payload: .pinAccepted(deviceSecret: sharedSecret)),
                to: peer
            )
            // paired now carries the server proof so iOS can verify the Mac
            // knows the rotated secret before committing it to the Keychain.
            try server.send(
                RemoteEnvelope(payload: .paired(sessionToken: sessionToken, serverProof: serverProof)),
                to: peer
            )
            TrustedDeviceStore.shared.updateSecret(sharedSecret, for: deviceID)
            TrustedDeviceStore.shared.updateMAC(mac, for: deviceID)
        } catch {
            pairing.invalidateSession()
            server.restart()
        }
    }

    // MARK: - Command dispatch

    private func dispatch(envelope: RemoteEnvelope, from peer: MCPeerID) async {
        // No session or no token presented: silently drop, matching the
        // pre-pairing quiet period. A mismatched token gets an explicit error.
        guard pairing.sessionToken != nil, let presented = envelope.sessionToken else { return }
        guard pairing.isAuthorized(presentedToken: presented, peer: peer) else {
            let errPayload = RemoteEnvelope.Payload.error(RemoteError(commandId: envelope.id, message: "Unauthorized"))
            do {
                try server.send(RemoteEnvelope(id: envelope.id, payload: errPayload), to: peer)
            } catch {
                log.error("failed to send Unauthorized error: \(error)")
            }
            return
        }
        guard case .command(let cmd) = envelope.payload else { return }
        guard let responsePayload = await dispatcher.dispatch(cmd, commandId: envelope.id, connectedPeerCount: server.connectedPeers.count) else { return }
        if case .volumeState(let state) = responsePayload { volumeState = state }
        do {
            try server.send(RemoteEnvelope(id: envelope.id, payload: responsePayload), to: peer)
        } catch {
            log.error("response send failed: \(error)")
        }
    }
}
