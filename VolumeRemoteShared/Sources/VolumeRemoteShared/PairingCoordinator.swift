import Foundation
import CryptoKit

/// Persistence the pairing flow needs from the host. The Mac app backs this
/// with the Keychain; tests back it with an in-memory dictionary.
public protocol TrustedDeviceStoring: AnyObject {
    func isTrusted(_ deviceID: UUID) -> Bool
    func sharedSecret(for deviceID: UUID) -> Data?
    func addTrusted(deviceID: UUID, deviceName: String, pairedAt: Date)
}

/// Side effect the host must execute in response to a pairing event, in order.
/// The coordinator owns the authentication state machine; transport sends,
/// panel UI, and Keychain writes stay with the host.
public enum PairingEffect {
    /// Send this payload to the peer that submitted the PIN.
    case send(RemoteEnvelope.Payload)
    case showPinPanel
    case closePinPanel
    /// Authentication succeeded. The host persists `sharedSecret` for the device
    /// and replies macInfo → pinAccepted → paired(sessionToken, serverProof).
    /// `serverProof` = HMAC-SHA256(sharedSecret, "server-proof" ‖ transcriptHash)
    case established(deviceID: UUID, deviceName: String, sessionToken: String, sharedSecret: Data, serverProof: Data)
}

/// The pairing / re-auth state machine, extracted from the Mac app so it can
/// be unit-tested without MultipeerConnectivity, Keychain, or UI.
///
/// Flow (mirrors README "Pairing & session-token flow"):
///   peerConnected  → fresh 32-byte nonce, pinChallenge payload
///   handlePinSubmit:
///     trusted + empty PIN + valid HMAC(nonce)  → established (silent re-auth)
///     trusted + empty PIN + invalid HMAC       → pinResyncRequired (secrets drifted)
///     unknown + empty PIN                      → pinResyncRequired (must PIN-pair)
///     correct PIN                              → device trusted, established
///     wrong PIN                                → pinRejected / pinLocked
///
/// A nonce authenticates exactly once: it is consumed on success and replaced
/// only by the next peerConnected challenge.
@MainActor
public final class PairingCoordinator<Peer: Hashable> {

    public private(set) var sessionToken: String?
    public private(set) var authenticatedPeer: Peer?
    private var pendingNonce: [Peer: Data] = [:]
    private var pendingMacID: [Peer: UUID] = [:]
    private var lastPairingActivity: [Peer: Date] = [:]

    public let pinManager: PinManager
    private let store: TrustedDeviceStoring

    // Injectable for deterministic tests.
    public var now: () -> Date = { Date() }
    public var makeNonce: () -> Data = {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }
    public var makeSessionToken: () -> String = { UUID().uuidString }
    public var makeSharedSecret: () -> Data = {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }
    /// Computes HMAC-SHA256(secret, message) for the server proof.
    /// Injected so tests can supply deterministic output.
    public var makeServerProof: (_ secret: Data, _ message: Data) -> Data = { secret, message in
        Data(HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: secret)))
    }

    public init(pinManager: PinManager, store: TrustedDeviceStoring) {
        self.pinManager = pinManager
        self.store = store
    }

    // MARK: - Peer lifecycle

    /// Issue a fresh challenge for a newly connected peer.
    public func peerConnected(_ peer: Peer, macID: UUID) -> RemoteEnvelope.Payload {
        let nonce = makeNonce()
        pendingNonce[peer] = nonce
        pendingMacID[peer] = macID
        lastPairingActivity[peer] = now()
        return .pinChallenge(nonce: nonce, macID: macID)
    }

    /// Returns true when the disconnecting peer held the session, so the host
    /// knows the connection is gone rather than merely a scan passing by.
    @discardableResult
    public func peerDisconnected(_ peer: Peer) -> Bool {
        pendingNonce.removeValue(forKey: peer)
        pendingMacID.removeValue(forKey: peer)
        lastPairingActivity.removeValue(forKey: peer)
        guard peer == authenticatedPeer else { return false }
        invalidateSession()
        return true
    }

    /// Drop the live session without touching per-peer challenge state
    /// (used when the paired-handshake sends fail and the host restarts).
    public func invalidateSession() {
        sessionToken = nil
        authenticatedPeer = nil
    }

    /// "Unpair All" — clears session, challenges, and PIN state. Clearing the
    /// trust store itself stays with the host (it owns persistence).
    public func reset() {
        invalidateSession()
        pendingNonce.removeAll()
        pendingMacID.removeAll()
        lastPairingActivity.removeAll()
        pinManager.reset()
    }

    // MARK: - Kick policy

    public func isAuthenticated(_ peer: Peer) -> Bool { peer == authenticatedPeer }

    /// Whether an unauthenticated peer has been idle long enough to evict.
    public func shouldKick(_ peer: Peer, idleWindow: TimeInterval) -> Bool {
        guard peer != authenticatedPeer else { return false }
        return PairingKickPolicy.shouldKick(
            lastActivity: lastPairingActivity[peer],
            now: now(),
            idleWindow: idleWindow
        )
    }

    public func clearActivity(for peer: Peer) {
        lastPairingActivity.removeValue(forKey: peer)
    }

    // MARK: - PIN submit

    public func handlePinSubmit(pin: String, deviceID: UUID, deviceName: String, response: Data, peer: Peer) -> [PairingEffect] {
        lastPairingActivity[peer] = now()

        if pin.isEmpty, store.isTrusted(deviceID) {
            let secret = store.sharedSecret(for: deviceID) ?? Data()
            if !secret.isEmpty, let nonce = pendingNonce[peer] {
                let key = SymmetricKey(data: secret)
                if HMAC<SHA256>.isValidAuthenticationCode(response, authenticating: nonce, using: key) {
                    return establish(peer: peer, deviceID: deviceID, deviceName: deviceName)
                }
                // Secrets out of sync — iOS drops its copy and re-pairs with a PIN.
                refreshPinIfNeeded(deviceName: deviceName)
                return [.send(.pinResyncRequired), .showPinPanel]
            }
            // Stale trust entry (empty secret) or no outstanding challenge —
            // fall through to the PIN path below.
        }

        if pin.isEmpty {
            // Unknown device attempting silent auth.
            refreshPinIfNeeded(deviceName: deviceName)
            return [.showPinPanel, .send(.pinResyncRequired)]
        }
        if pinManager.validate(pin) {
            store.addTrusted(deviceID: deviceID, deviceName: deviceName, pairedAt: now())
            return establish(peer: peer, deviceID: deviceID, deviceName: deviceName)
        }
        if pinManager.isLocked {
            return [.showPinPanel, .send(.pinLocked)]
        }
        return [.showPinPanel, .send(.pinRejected(attemptsRemaining: pinManager.attemptsLeft))]
    }

    private func refreshPinIfNeeded(deviceName: String) {
        if pinManager.currentPIN == nil || pinManager.isExpired {
            pinManager.displayDeviceName = deviceName
            _ = pinManager.generate()
        }
    }

    private func establish(peer: Peer, deviceID: UUID, deviceName: String) -> [PairingEffect] {
        // Consume nonce and macID — a challenge authenticates exactly once.
        let nonce = pendingNonce.removeValue(forKey: peer) ?? Data()
        let macID = pendingMacID.removeValue(forKey: peer) ?? UUID()
        let token = makeSessionToken()
        sessionToken = token
        authenticatedPeer = peer
        let sharedSecret = makeSharedSecret()
        // Server proof: HMAC-SHA256(sharedSecret, "server-proof" ‖ transcriptHash)
        // The transcript binds the nonce, both device identities, and the
        // protocol version so a proof from a different session cannot be replayed.
        let transcriptHash = RemoteEnvelope.pairingTranscriptHash(
            nonce: nonce, deviceID: deviceID, macID: macID,
            protocolVersion: RemoteEnvelope.currentVersion
        )
        let proofMessage = Data("server-proof".utf8) + transcriptHash
        let serverProof = makeServerProof(sharedSecret, proofMessage)
        return [
            .closePinPanel,
            .established(deviceID: deviceID, deviceName: deviceName, sessionToken: token, sharedSecret: sharedSecret, serverProof: serverProof),
        ]
    }

    // MARK: - Command authorization

    /// Timing-safe token check: compares fixed-length SHA-256 digests rather
    /// than variable-length strings.
    public func isAuthorized(presentedToken: String) -> Bool {
        guard let token = sessionToken else { return false }
        return SHA256.hash(data: Data(presentedToken.utf8)) == SHA256.hash(data: Data(token.utf8))
    }

    /// Combined check: the presenting peer must be the authenticated peer AND
    /// pass the timing-safe token comparison. A captured token replayed by any
    /// other connected peer is rejected here before reaching command dispatch.
    public func isAuthorized(presentedToken: String, peer: Peer) -> Bool {
        guard peer == authenticatedPeer else { return false }
        return isAuthorized(presentedToken: presentedToken)
    }
}
