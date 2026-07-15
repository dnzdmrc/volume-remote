import Foundation
import CryptoKit

// MARK: - Error type

public enum ClientPairingError: Error, Sendable, Equatable {
    /// A payload arrived in the wrong phase (e.g. `paired` while idle).
    case outOfOrderMessage(currentPhase: String)
    /// Mac's server proof did not verify — reject and reset.
    case serverProofInvalid
    /// `pinAccepted` arrived outside of the `submitted` phase.
    case unsolicitedPinAccepted
    /// `paired` arrived while the coordinator was not in `awaitingProof`.
    case unsolicitedPaired
}

// MARK: - Phase

/// Internal state of the iOS-side pairing handshake.
public enum ClientPairingPhase: Sendable {
    case idle
    /// Received pinChallenge; waiting for the user or HMAC auto-response.
    case challenged(nonce: Data, macID: UUID)
    /// Sent pinSubmit; waiting for Mac responses.
    case submitted(nonce: Data, macID: UUID, deviceID: UUID, wifiMAC: String?)
    /// Received pinAccepted; waiting for paired + server proof.
    case awaitingProof(nonce: Data, macID: UUID, deviceID: UUID, deviceSecret: Data, wifiMAC: String?)
    /// Fully authenticated; sessionToken is live.
    case authenticated(sessionToken: String)

    var name: String {
        switch self {
        case .idle:           return "idle"
        case .challenged:     return "challenged"
        case .submitted:      return "submitted"
        case .awaitingProof:  return "awaitingProof"
        case .authenticated:  return "authenticated"
        }
    }
}

// MARK: - Effects

/// Side-effects the host must execute in response to a pairing event.
public enum ClientPairingEffect: Sendable {
    /// Host should send this pinSubmit envelope to the Mac.
    case sendPinSubmit(pin: String, deviceID: UUID, deviceName: String, response: Data)
    /// Host should show the PIN entry UI.
    case notifyPinRequired(macName: String)
    /// Mac acknowledged the PIN/HMAC; host can show "waiting" UI.
    case notifyPinAccepted
    /// Mutual authentication succeeded. Host MUST persist deviceSecret and
    /// call its onAuthenticated callback. wifiMAC is for Wake-on-LAN only.
    case notifyAuthenticated(sessionToken: String, macID: UUID, wifiMAC: String?, deviceSecret: Data)
    case notifyPinRejected(attemptsRemaining: Int)
    case notifyPinLocked
    /// Host must clear the stored secret for `macID` (nil when the resync
    /// arrived outside a handshake) and re-pair via PIN.
    case notifyResyncRequired(macID: UUID?)
    /// Protocol violation — coordinator has reset to idle; host should
    /// cancel timeouts and log/surface the error.
    case protocolViolation(ClientPairingError)
}

// MARK: - Coordinator

/// iOS-side pairing state machine, mirroring the Mac's PairingCoordinator.
/// Pure: no MPC, no UIKit, no Keychain imports — those stay in RemoteController.
///
/// Phases:
///   idle → (pinChallenge) → challenged
///   challenged → (submitPIN / auto-HMAC) → submitted
///   submitted → (macInfo) → submitted (wifiMAC updated)
///   submitted → (pinAccepted) → awaitingProof
///   awaitingProof → (paired + valid proof) → authenticated
///
/// Any out-of-order or unauthenticated message causes a reset to idle.
@MainActor
public final class ClientPairingCoordinator {

    public private(set) var phase: ClientPairingPhase = .idle

    // MARK: - Injectable dependencies

    /// Look up the stored shared secret for a given macID; nil if not trusted.
    public var lookupSecret: (UUID) -> Data? = { _ in nil }
    /// Compute HMAC-SHA256(secret, data). Injectable for deterministic tests.
    public var computeHMAC: (Data, Data) -> Data = { secret, data in
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: secret)))
    }
    /// Verify that `proof` == HMAC-SHA256(secret, message). Constant-time.
    public var verifyServerProof: (_ secret: Data, _ message: Data, _ proof: Data) -> Bool = { secret, message, proof in
        guard !secret.isEmpty else { return false }
        return HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: message, using: SymmetricKey(data: secret))
    }
    /// Stable device identity. Injectable so tests can use a fixed UUID.
    public var deviceID: () -> UUID = { UUID() }
    /// Device display name sent in pinSubmit.
    public var deviceName: () -> String = { "" }

    public init() {}

    // MARK: - Reset

    /// Full reset — call on disconnect, timeout, peer change, or protocol violation.
    public func reset() {
        phase = .idle
    }

    public var sessionToken: String? {
        if case .authenticated(let tok) = phase { return tok }
        return nil
    }

    // MARK: - Incoming payload dispatch

    /// Process a payload received from the Mac. Returns effects the host must execute.
    public func handle(
        payload: RemoteEnvelope.Payload,
        peerName: String,
        protocolVersion: Int = RemoteEnvelope.currentVersion
    ) -> [ClientPairingEffect] {
        switch payload {
        case .macInfo(let info):
            return handleMacInfo(info)
        case .pinChallenge(let nonce, let macID):
            return handleChallenge(nonce: nonce, macID: macID, peerName: peerName)
        case .pinAccepted(let deviceSecret):
            return handlePinAccepted(deviceSecret: deviceSecret)
        case .paired(let token, let serverProof):
            return handlePaired(token: token, serverProof: serverProof, protocolVersion: protocolVersion)
        case .pinRejected(let remaining):
            // The Mac keeps its challenge nonce pending across rejections, so a
            // retry with the same nonce is valid — drop back to `challenged`
            // instead of idle, or submitPIN would dead-end on its phase guard.
            if case .submitted(let nonce, let macID, _, _) = phase, remaining > 0 {
                phase = .challenged(nonce: nonce, macID: macID)
            } else {
                phase = .idle
            }
            return [.notifyPinRejected(attemptsRemaining: remaining)]
        case .pinLocked:
            phase = .idle
            return [.notifyPinLocked]
        case .pinResyncRequired:
            // Secrets drifted: surface the macID so the host can clear its stale
            // copy, and stay in `challenged` (Mac's nonce is still pending) so
            // the user can immediately re-pair with the on-screen PIN.
            if case .submitted(let nonce, let macID, _, _) = phase {
                phase = .challenged(nonce: nonce, macID: macID)
                return [.notifyResyncRequired(macID: macID)]
            }
            phase = .idle
            return [.notifyResyncRequired(macID: nil)]
        default:
            return []
        }
    }

    // MARK: - User action

    /// Called when the user submits a PIN from the UI. Must be in `challenged` phase.
    public func submitPIN(_ pin: String) -> [ClientPairingEffect] {
        guard case .challenged(let nonce, let macID) = phase else {
            let err = ClientPairingError.outOfOrderMessage(currentPhase: phase.name)
            phase = .idle
            return [.protocolViolation(err)]
        }
        let id = deviceID()
        phase = .submitted(nonce: nonce, macID: macID, deviceID: id, wifiMAC: nil)
        return [.sendPinSubmit(pin: pin, deviceID: id, deviceName: deviceName(), response: Data())]
    }

    // MARK: - Private handlers

    private func handleChallenge(nonce: Data, macID: UUID, peerName: String) -> [ClientPairingEffect] {
        // A new challenge always restarts the flow, even if we were mid-handshake.
        let id = deviceID()
        if let secret = lookupSecret(macID) {
            let hmac = computeHMAC(secret, nonce)
            phase = .submitted(nonce: nonce, macID: macID, deviceID: id, wifiMAC: nil)
            return [.sendPinSubmit(pin: "", deviceID: id, deviceName: deviceName(), response: hmac)]
        }
        phase = .challenged(nonce: nonce, macID: macID)
        return [.notifyPinRequired(macName: peerName)]
    }

    private func handleMacInfo(_ info: MacInfoPayload) -> [ClientPairingEffect] {
        switch phase {
        case .submitted(let nonce, let macID, let devID, _):
            // macInfo arrives before pinAccepted in finishPairing — update wifiMAC.
            phase = .submitted(nonce: nonce, macID: macID, deviceID: devID, wifiMAC: info.wifiMACAddress)
            return []
        case .authenticated:
            // Post-auth macInfo (e.g. interface change) — update silently.
            return []
        default:
            // Out of order (idle or awaitingProof): reject to fail closed.
            let err = ClientPairingError.outOfOrderMessage(currentPhase: phase.name)
            phase = .idle
            return [.protocolViolation(err)]
        }
    }

    private func handlePinAccepted(deviceSecret: Data) -> [ClientPairingEffect] {
        guard case .submitted(let nonce, let macID, let devID, let wifiMAC) = phase else {
            let err = ClientPairingError.unsolicitedPinAccepted
            phase = .idle
            return [.protocolViolation(err)]
        }
        phase = .awaitingProof(nonce: nonce, macID: macID, deviceID: devID, deviceSecret: deviceSecret, wifiMAC: wifiMAC)
        return [.notifyPinAccepted]
    }

    private func handlePaired(token: String, serverProof: Data, protocolVersion: Int) -> [ClientPairingEffect] {
        guard case .awaitingProof(let nonce, let macID, let devID, let deviceSecret, let wifiMAC) = phase else {
            let err: ClientPairingError = (phase.name == "idle")
                ? .unsolicitedPaired
                : .outOfOrderMessage(currentPhase: phase.name)
            phase = .idle
            return [.protocolViolation(err)]
        }
        // Verify server proof: HMAC-SHA256(deviceSecret, "server-proof" ‖ transcriptHash)
        let transcriptHash = RemoteEnvelope.pairingTranscriptHash(
            nonce: nonce, deviceID: devID, macID: macID, protocolVersion: protocolVersion
        )
        let message = Data("server-proof".utf8) + transcriptHash
        guard verifyServerProof(deviceSecret, message, serverProof) else {
            phase = .idle
            return [.protocolViolation(.serverProofInvalid)]
        }
        phase = .authenticated(sessionToken: token)
        return [.notifyAuthenticated(sessionToken: token, macID: macID, wifiMAC: wifiMAC, deviceSecret: deviceSecret)]
    }
}
