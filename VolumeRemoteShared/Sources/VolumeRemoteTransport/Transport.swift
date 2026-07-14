import Foundation
import MultipeerConnectivity
import VolumeRemoteShared
#if canImport(UIKit)
import UIKit
#endif

public let kServiceType = "volumeremote"

/// Upper bound for a single incoming envelope. Real envelopes are well under
/// 1 KB; anything bigger is rejected before it reaches JSONDecoder so a peer
/// that passed the MPC handshake (but not protocol auth) can't force large
/// allocations.
public let kMaxEnvelopeBytes = 65_536

private func _encode(_ envelope: RemoteEnvelope) throws -> Data {
    try JSONEncoder().encode(envelope)
}

private func _decode(_ data: Data) throws -> RemoteEnvelope {
    try JSONDecoder().decode(RemoteEnvelope.self, from: data)
}

public enum TransportError: Error, Sendable {
    case notConnected
    case versionMismatch(remote: Int, local: Int)
    case oversizedPacket(bytes: Int)
    /// The envelope claims a protocolVersion too low for the command it carries.
    case commandVersionMismatch(claimed: Int, required: Int)
}

// MARK: - MacTransportServer

public final class MacTransportServer: NSObject {
    private let myPeer: MCPeerID
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private let pairingLock = NSLock()
    private var pairingInFlight = false

    public var onCommand: ((RemoteEnvelope, MCPeerID) -> Void)?
    public var onPeerStateChange: ((MCPeerID, MCSessionState) -> Void)?
    /// Called on an arbitrary queue when an iOS device requests to pair. Call `respond(true/false)` to accept or deny.
    public var onPairingRequest: ((MCPeerID, @escaping (Bool) -> Void) -> Void)?
    /// Called when the advertiser fails to start (e.g. Bluetooth off, permission denied).
    public var onStartError: ((Error) -> Void)?
    /// Called when an incoming packet is invalid (decode failure or protocol version mismatch); carries the raw data and error.
    public var onInvalidPacket: ((Data, Error) -> Void)?

    public init(displayName: String = ProcessInfo.processInfo.hostName) {
        self.myPeer = MCPeerID(displayName: displayName)
        super.init()
    }

    public func start() {
        let s = MCSession(peer: myPeer, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s

        let ad = MCNearbyServiceAdvertiser(peer: myPeer, discoveryInfo: ["v": "1"], serviceType: kServiceType)
        ad.delegate = self
        advertiser = ad
        ad.startAdvertisingPeer()
    }

    public func stop() {
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        let dying = session
        session = nil
        dying?.delegate = nil
        DispatchQueue.global(qos: .background).async { dying?.disconnect() }
    }

    public var connectedPeers: [MCPeerID] {
        session?.connectedPeers ?? []
    }

    private var pendingRestart: DispatchWorkItem?

    /// Tear down and re-advertise. `stop()` hands the old session to a
    /// background queue to disconnect; the delay keeps the new session from
    /// being brought up while that teardown is still in flight. Callers that
    /// have already debounced (e.g. the disconnect handler) pass 0.
    ///
    /// Re-entrant calls cancel the previously scheduled start, and the work
    /// item stops again before starting — otherwise two overlapping restarts
    /// could each bring up a session, orphaning the first advertiser with its
    /// delegate still wired.
    public func restart(after delay: TimeInterval = 0.3) {
        pendingRestart?.cancel()
        stop()
        let work = DispatchWorkItem { [weak self] in
            self?.stop()
            self?.start()
        }
        pendingRestart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay), execute: work)
    }

    public func send(_ envelope: RemoteEnvelope, to peer: MCPeerID, reliable: Bool = true) throws {
        guard let session else { throw TransportError.notConnected }
        let data = try _encode(envelope)
        try session.send(data, toPeers: [peer], with: reliable ? .reliable : .unreliable)
    }
}

extension MacTransportServer: MCSessionDelegate {
    public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        onPeerStateChange?(peerID, state)
    }

    public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard data.count <= kMaxEnvelopeBytes else {
            onInvalidPacket?(Data(), TransportError.oversizedPacket(bytes: data.count))
            return
        }
        do {
            let envelope = try _decode(data)
            guard envelope.protocolVersion <= RemoteEnvelope.currentVersion else {
                let err = TransportError.versionMismatch(remote: envelope.protocolVersion, local: RemoteEnvelope.currentVersion)
                onInvalidPacket?(data, err)
                return
            }
            if let v = envelope.commandVersionViolation() {
                let err = TransportError.commandVersionMismatch(claimed: v.claimed, required: v.required)
                onInvalidPacket?(data, err)
                return
            }
            onCommand?(envelope, peerID)
        } catch {
            onInvalidPacket?(data, error)
        }
    }

    public func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    public func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    public func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension MacTransportServer: MCNearbyServiceAdvertiserDelegate {
    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        guard session?.connectedPeers.isEmpty == true else {
            invitationHandler(false, nil)
            return
        }
        // Atomically check-and-set pairingInFlight — advertiser delegate and respond
        // closure run on different queues so the bare var would race.
        pairingLock.lock()
        guard !pairingInFlight else {
            pairingLock.unlock()
            invitationHandler(false, nil)
            return
        }
        pairingInFlight = true
        pairingLock.unlock()

        guard let onPairingRequest else {
            // No handler wired up — refuse rather than silently accepting.
            pairingLock.lock()
            pairingInFlight = false
            pairingLock.unlock()
            invitationHandler(false, nil)
            return
        }
        let currentSession = session
        onPairingRequest(peerID) { [weak self] accepted in
            self?.pairingLock.lock()
            self?.pairingInFlight = false
            self?.pairingLock.unlock()
            invitationHandler(accepted, accepted ? currentSession : nil)
        }
    }

    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        onStartError?(error)
    }
}

// MARK: - iOSTransportClient

public final class iOSTransportClient: NSObject {
    private let myPeer: MCPeerID
    private var session: MCSession?
    private var browser: MCNearbyServiceBrowser?
    public private(set) var discoveredPeers: [MCPeerID] = []
    public private(set) var connectedPeer: MCPeerID?

    public var onStateChange: ((MCPeerID, MCSessionState) -> Void)?
    public var onResponse: ((RemoteEnvelope) -> Void)?
    public var onPeerDiscovered: ((MCPeerID) -> Void)?
    public var onPeerLost: ((MCPeerID) -> Void)?
    /// Called when the browser fails to start (e.g. Bluetooth off, permission denied).
    public var onStartError: ((Error) -> Void)?
    /// Called when an incoming packet is invalid (decode failure or protocol version mismatch); carries the raw data and error.
    public var onInvalidPacket: ((Data, Error) -> Void)?

    public init(displayName: String = {
        #if canImport(UIKit)
        return UIDevice.current.name
        #else
        return "iPhone"
        #endif
    }()) {
        self.myPeer = MCPeerID(displayName: displayName)
        super.init()
    }

    public func startBrowsing() {
        let s = MCSession(peer: myPeer, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s

        let b = MCNearbyServiceBrowser(peer: myPeer, serviceType: kServiceType)
        b.delegate = self
        browser = b
        b.startBrowsingForPeers()
    }

    public func stopBrowsing() {
        browser?.stopBrowsingForPeers()
        browser = nil
        let dying = session
        session = nil
        connectedPeer = nil
        discoveredPeers = []
        dying?.delegate = nil
        DispatchQueue.global(qos: .background).async { dying?.disconnect() }
    }

    public func connect(to peer: MCPeerID) {
        guard let session, let browser else { return }
        browser.invitePeer(peer, to: session, withContext: nil, timeout: 60)
    }

    public func send(_ envelope: RemoteEnvelope, reliable: Bool = true) throws {
        guard let session, let peer = connectedPeer else { throw TransportError.notConnected }
        let data = try _encode(envelope)
        try session.send(data, toPeers: [peer], with: reliable ? .reliable : .unreliable)
    }
}

extension iOSTransportClient: MCSessionDelegate {
    public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch state {
            case .connected:
                self.connectedPeer = peerID
                self.onStateChange?(peerID, state)
            case .notConnected where peerID == self.connectedPeer:
                // Our established connection dropped.
                self.connectedPeer = nil
                self.onStateChange?(peerID, state)
            case .notConnected where self.connectedPeer == nil:
                // Failed invite / rejected connection — never reached .connected.
                self.onStateChange?(peerID, state)
            default:
                break
            }
        }
    }

    public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard data.count <= kMaxEnvelopeBytes else {
            let err = TransportError.oversizedPacket(bytes: data.count)
            DispatchQueue.main.async { [weak self] in self?.onInvalidPacket?(Data(), err) }
            return
        }
        do {
            let envelope = try _decode(data)
            guard envelope.protocolVersion <= RemoteEnvelope.currentVersion else {
                let err = TransportError.versionMismatch(remote: envelope.protocolVersion, local: RemoteEnvelope.currentVersion)
                DispatchQueue.main.async { [weak self] in self?.onInvalidPacket?(data, err) }
                return
            }
            if let v = envelope.commandVersionViolation() {
                let err = TransportError.commandVersionMismatch(claimed: v.claimed, required: v.required)
                DispatchQueue.main.async { [weak self] in self?.onInvalidPacket?(data, err) }
                return
            }
            DispatchQueue.main.async { [weak self] in self?.onResponse?(envelope) }
        } catch {
            DispatchQueue.main.async { [weak self] in self?.onInvalidPacket?(data, error) }
        }
    }

    public func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    public func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    public func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension iOSTransportClient: MCNearbyServiceBrowserDelegate {
    public func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard info?["v"] == "1" else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !self.discoveredPeers.contains(peerID) {
                self.discoveredPeers.append(peerID)
            }
            self.onPeerDiscovered?(peerID)
        }
    }

    public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.discoveredPeers.removeAll { $0 == peerID }
            self.onPeerLost?(peerID)
        }
    }

    public func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        onStartError?(error)
    }
}
