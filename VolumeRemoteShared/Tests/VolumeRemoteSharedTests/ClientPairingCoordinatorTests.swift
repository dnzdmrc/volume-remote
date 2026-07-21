import Foundation
import CryptoKit
import Testing
@testable import VolumeRemoteShared

/// Tests for ClientPairingCoordinator — the iOS-side pairing state machine.
/// Covers adversarial messages, out-of-order sequences, replay prevention,
/// and both happy-path flows (PIN and HMAC re-auth) with real proof verification.
@Suite @MainActor struct ClientPairingCoordinatorTests {

    private static let macID   = UUID()
    private static let devID   = UUID()
    private static let nonce   = Data(repeating: 0xAB, count: 32)
    private static let secret  = Data(repeating: 0xCD, count: 32)

    private func makeCoordinator(hasStoredSecret: Bool = false) -> ClientPairingCoordinator {
        let c = ClientPairingCoordinator()
        c.deviceID   = { Self.devID }
        c.deviceName = { "TestDevice" }
        c.lookupSecret = { _ in hasStoredSecret ? Self.secret : nil }
        return c
    }

    /// Compute the same server proof the Mac-side PairingCoordinator would send.
    private func makeServerProof(secret: Data = ClientPairingCoordinatorTests.secret,
                                  nonce: Data = ClientPairingCoordinatorTests.nonce,
                                  devID: UUID = ClientPairingCoordinatorTests.devID,
                                  macID: UUID = ClientPairingCoordinatorTests.macID) -> Data {
        let transcriptHash = RemoteEnvelope.pairingTranscriptHash(
            nonce: nonce, deviceID: devID, macID: macID,
            protocolVersion: RemoteEnvelope.currentVersion
        )
        let message = Data("server-proof".utf8) + transcriptHash
        return Data(HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: secret)))
    }

    private func containsViolation(_ effects: [ClientPairingEffect], _ expected: ClientPairingError) -> Bool {
        effects.contains { if case .protocolViolation(let e) = $0 { return e == expected }; return false }
    }

    // MARK: - Adversarial: unsolicited paired from idle

    @Test func unsolicitedPaired_fromIdle_rejected() {
        let c = makeCoordinator()
        let proof = makeServerProof()
        let effects = c.handle(payload: .paired(sessionToken: "t", serverProof: proof), peerName: "Mac")
        #expect(containsViolation(effects, .unsolicitedPaired))
        if case .idle = c.phase { } else { Issue.record("coordinator not reset to idle") }
        #expect(c.sessionToken == nil)
    }

    // MARK: - Adversarial: wrong server proof

    @Test func wrongServerProof_rejected() {
        let c = makeCoordinator()
        _ = c.handle(payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "Mac")
        _ = c.submitPIN("1234")
        _ = c.handle(payload: .macInfo(MacInfoPayload(wifiMACAddress: nil, macID: Self.macID)), peerName: "Mac")
        _ = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "Mac")

        let wrongProof = Data(repeating: 0xFF, count: 32)
        let effects = c.handle(payload: .paired(sessionToken: "t", serverProof: wrongProof), peerName: "Mac")

        #expect(containsViolation(effects, .serverProofInvalid))
        if case .idle = c.phase { } else { Issue.record("coordinator not reset to idle after bad proof") }
        #expect(c.sessionToken == nil)
    }

    // MARK: - Adversarial: out-of-order pinAccepted from idle

    @Test func unsolicitedPinAccepted_fromIdle_rejected() {
        let c = makeCoordinator()
        let effects = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "Mac")
        #expect(containsViolation(effects, .unsolicitedPinAccepted))
        if case .idle = c.phase { } else { Issue.record("coordinator not reset") }
    }

    // MARK: - Adversarial: pinAccepted while still in challenged (no submit yet)

    @Test func pinAccepted_fromChallenged_rejected() {
        let c = makeCoordinator()
        _ = c.handle(payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "Mac")
        // Don't submitPIN — go directly to pinAccepted.
        let effects = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "Mac")
        #expect(containsViolation(effects, .unsolicitedPinAccepted))
        if case .idle = c.phase { } else { Issue.record("coordinator not reset") }
    }

    // MARK: - Adversarial: replayed paired from a previous transcript

    @Test func replayedPaired_afterAuthenticated_rejected() {
        let c = makeCoordinator()
        let proof = makeServerProof()

        // Complete a full handshake.
        _ = c.handle(payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "Mac")
        _ = c.submitPIN("1234")
        _ = c.handle(payload: .macInfo(MacInfoPayload(wifiMACAddress: nil, macID: Self.macID)), peerName: "Mac")
        _ = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "Mac")
        let firstAuth = c.handle(payload: .paired(sessionToken: "tok-1", serverProof: proof), peerName: "Mac")

        guard firstAuth.contains(where: { if case .notifyAuthenticated = $0 { return true }; return false }) else {
            Issue.record("first auth did not produce notifyAuthenticated"); return
        }
        #expect(c.sessionToken == "tok-1")

        // Replay the same paired message — coordinator is now in authenticated, not awaitingProof.
        let replayEffects = c.handle(payload: .paired(sessionToken: "tok-1", serverProof: proof), peerName: "Mac")
        // Must NOT re-authenticate or produce notifyAuthenticated.
        #expect(!replayEffects.contains { if case .notifyAuthenticated = $0 { return true }; return false })
        #expect(containsViolation(replayEffects, .outOfOrderMessage(currentPhase: "authenticated")))
        // After the violation the coordinator resets.
        if case .idle = c.phase { } else { Issue.record("coordinator not reset after replay") }
    }

    // MARK: - Adversarial: replayed proof with a new nonce (cross-session replay)

    @Test func replayedProof_differentNonce_rejected() {
        let c = makeCoordinator()
        let proof = makeServerProof() // computed over Self.nonce

        // Start a new session with a different nonce.
        let newNonce = Data(repeating: 0x99, count: 32)
        _ = c.handle(payload: .pinChallenge(nonce: newNonce, macID: Self.macID), peerName: "Mac")
        _ = c.submitPIN("1234")
        _ = c.handle(payload: .macInfo(MacInfoPayload(wifiMACAddress: nil, macID: Self.macID)), peerName: "Mac")
        _ = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "Mac")

        // Inject proof from the old transcript (different nonce) — must fail.
        let effects = c.handle(payload: .paired(sessionToken: "tok", serverProof: proof), peerName: "Mac")
        #expect(containsViolation(effects, .serverProofInvalid))
    }

    // MARK: - Adversarial: disconnect mid-handshake resets

    @Test func disconnect_midHandshake_resets() {
        let c = makeCoordinator()
        _ = c.handle(payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "Mac")
        _ = c.submitPIN("1234")
        // Simulate disconnect (host calls reset).
        c.reset()
        if case .idle = c.phase { } else { Issue.record("not idle after reset") }
        #expect(c.sessionToken == nil)
    }

    // MARK: - Happy path: PIN pairing with valid server proof

    @Test func happyPath_pinPairing_validProof() {
        let c = makeCoordinator(hasStoredSecret: false)
        let proof = makeServerProof()

        let challengeEffects = c.handle(
            payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "TestMac"
        )
        #expect(challengeEffects.contains { if case .notifyPinRequired = $0 { return true }; return false })

        let submitEffects = c.submitPIN("9999")
        guard let sendEffect = submitEffects.first,
              case .sendPinSubmit(let pin, let devID, _, let response) = sendEffect else {
            Issue.record("no sendPinSubmit effect"); return
        }
        #expect(pin == "9999")
        #expect(devID == Self.devID)
        #expect(response.isEmpty)

        _ = c.handle(payload: .macInfo(MacInfoPayload(wifiMACAddress: "aa:bb", macID: Self.macID)), peerName: "TestMac")

        let acceptedEffects = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "TestMac")
        #expect(acceptedEffects.contains { if case .notifyPinAccepted = $0 { return true }; return false })

        let pairedEffects = c.handle(
            payload: .paired(sessionToken: "tok-pin", serverProof: proof), peerName: "TestMac"
        )

        guard let authEffect = pairedEffects.first,
              case .notifyAuthenticated(let token, let macID, let wifiMAC, let secret) = authEffect else {
            Issue.record("no notifyAuthenticated effect"); return
        }
        #expect(token == "tok-pin")
        #expect(macID == Self.macID)
        #expect(wifiMAC == "aa:bb")
        #expect(secret == Self.secret)
        #expect(c.sessionToken == "tok-pin")
    }

    // MARK: - Happy path: HMAC re-auth with valid server proof

    @Test func happyPath_hmacReAuth_validProof() {
        let c = makeCoordinator(hasStoredSecret: true)
        let proof = makeServerProof()

        // Challenge triggers automatic HMAC response (no PIN prompt).
        let challengeEffects = c.handle(
            payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "TestMac"
        )
        guard let sendEffect = challengeEffects.first,
              case .sendPinSubmit(let pin, _, _, let response) = sendEffect else {
            Issue.record("no sendPinSubmit for HMAC path"); return
        }
        #expect(pin.isEmpty)

        // Verify the HMAC the coordinator computed.
        let expectedHMAC = Data(HMAC<SHA256>.authenticationCode(
            for: Self.nonce, using: SymmetricKey(data: Self.secret)
        ))
        #expect(response == expectedHMAC)

        _ = c.handle(payload: .macInfo(MacInfoPayload(wifiMACAddress: nil, macID: Self.macID)), peerName: "TestMac")
        _ = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "TestMac")

        let pairedEffects = c.handle(
            payload: .paired(sessionToken: "tok-hmac", serverProof: proof), peerName: "TestMac"
        )
        #expect(pairedEffects.contains { if case .notifyAuthenticated = $0 { return true }; return false })
        #expect(c.sessionToken == "tok-hmac")
    }

    // MARK: - Retry: wrong PIN with attempts left keeps the challenge alive

    @Test func pinRejected_withAttemptsLeft_allowsRetry() {
        let c = makeCoordinator()
        let proof = makeServerProof()

        _ = c.handle(payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "Mac")
        _ = c.submitPIN("0000")
        let rejectedEffects = c.handle(payload: .pinRejected(attemptsRemaining: 2), peerName: "Mac")
        #expect(rejectedEffects.contains { if case .notifyPinRejected(2) = $0 { return true }; return false })
        if case .challenged = c.phase { } else { Issue.record("rejection should return to challenged, got \(c.phase.name)") }

        // Retry must produce a real send, not a protocol violation.
        let retryEffects = c.submitPIN("9999")
        guard case .sendPinSubmit(let pin, _, _, _) = retryEffects.first else {
            Issue.record("retry did not produce sendPinSubmit"); return
        }
        #expect(pin == "9999")

        // And the retried handshake completes (Mac kept the same nonce pending).
        _ = c.handle(payload: .macInfo(MacInfoPayload(wifiMACAddress: nil, macID: Self.macID)), peerName: "Mac")
        _ = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "Mac")
        _ = c.handle(payload: .paired(sessionToken: "tok-retry", serverProof: proof), peerName: "Mac")
        #expect(c.sessionToken == "tok-retry")
    }

    // MARK: - Retry: rejection with no attempts left resets to idle

    @Test func pinRejected_noAttemptsLeft_resetsToIdle() {
        let c = makeCoordinator()
        _ = c.handle(payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "Mac")
        _ = c.submitPIN("0000")
        _ = c.handle(payload: .pinRejected(attemptsRemaining: 0), peerName: "Mac")
        if case .idle = c.phase { } else { Issue.record("zero attempts left should reset to idle") }
    }

    // MARK: - Resync: drifted secret surfaces macID and allows immediate PIN re-pair

    @Test func resync_duringHmacReAuth_surfacesMacIDAndAllowsPin() {
        let c = makeCoordinator(hasStoredSecret: true)
        let proof = makeServerProof()

        // Auto-HMAC with a (drifted) stored secret puts us in submitted.
        _ = c.handle(payload: .pinChallenge(nonce: Self.nonce, macID: Self.macID), peerName: "Mac")
        let resyncEffects = c.handle(payload: .pinResyncRequired, peerName: "Mac")

        guard case .notifyResyncRequired(let macID) = resyncEffects.first else {
            Issue.record("no notifyResyncRequired effect"); return
        }
        #expect(macID == Self.macID)
        if case .challenged = c.phase { } else { Issue.record("resync should return to challenged, got \(c.phase.name)") }

        // The user can now pair with the on-screen PIN in the same session.
        let submitEffects = c.submitPIN("4242")
        guard case .sendPinSubmit = submitEffects.first else {
            Issue.record("PIN after resync did not produce sendPinSubmit"); return
        }
        _ = c.handle(payload: .macInfo(MacInfoPayload(wifiMACAddress: nil, macID: Self.macID)), peerName: "Mac")
        _ = c.handle(payload: .pinAccepted(deviceSecret: Self.secret), peerName: "Mac")
        _ = c.handle(payload: .paired(sessionToken: "tok-resync", serverProof: proof), peerName: "Mac")
        #expect(c.sessionToken == "tok-resync")
    }

    // MARK: - Resync: unsolicited (idle) carries no macID and stays idle

    @Test func resync_fromIdle_nilMacID_staysIdle() {
        let c = makeCoordinator()
        let effects = c.handle(payload: .pinResyncRequired, peerName: "Mac")
        guard case .notifyResyncRequired(let macID) = effects.first else {
            Issue.record("no notifyResyncRequired effect"); return
        }
        #expect(macID == nil)
        if case .idle = c.phase { } else { Issue.record("unsolicited resync should stay idle") }
    }
}
