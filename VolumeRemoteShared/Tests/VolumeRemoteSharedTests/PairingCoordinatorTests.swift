import Foundation
import CryptoKit
import Testing
@testable import VolumeRemoteShared

private final class MockStore: TrustedDeviceStoring {
    var secrets: [UUID: Data] = [:]
    var added: [(deviceID: UUID, deviceName: String)] = []

    func isTrusted(_ deviceID: UUID) -> Bool { secrets[deviceID] != nil }
    func sharedSecret(for deviceID: UUID) -> Data? { secrets[deviceID] }
    func addTrusted(deviceID: UUID, deviceName: String, pairedAt: Date) {
        // Mirrors TrustedDeviceStore.add: a fresh entry has no secret yet;
        // the host persists one after the paired handshake succeeds.
        secrets[deviceID] = Data()
        added.append((deviceID, deviceName))
    }
}

@Suite @MainActor struct PairingCoordinatorTests {
    private nonisolated static let epoch = Date(timeIntervalSince1970: 1_000_000)
    private static let macID = UUID()
    private static let deviceID = UUID()

    private let store = MockStore()

    private func makeCoordinator(startingAt date: Date = epoch) -> PairingCoordinator<String> {
        let pinManager = PinManager()
        pinManager.now = { date }
        let coordinator = PairingCoordinator<String>(pinManager: pinManager, store: store)
        coordinator.now = { date }
        coordinator.makeNonce = { Data(repeating: 0xAB, count: 32) }
        coordinator.makeSessionToken = { "token-1" }
        coordinator.makeSharedSecret = { Data(repeating: 0xCD, count: 32) }
        coordinator.makeServerProof = { _, _ in Data(repeating: 0xEF, count: 32) }
        return coordinator
    }

    private func challengeNonce(_ coordinator: PairingCoordinator<String>, peer: String) -> Data {
        guard case .pinChallenge(let nonce, let macID) = coordinator.peerConnected(peer, macID: Self.macID) else {
            Issue.record("peerConnected did not produce a pinChallenge")
            return Data()
        }
        #expect(macID == Self.macID)
        return nonce
    }

    private func establishedEffect(in effects: [PairingEffect]) -> (deviceID: UUID, token: String, secret: Data)? {
        for effect in effects {
            if case .established(let deviceID, _, let token, let secret, _) = effect {
                return (deviceID, token, secret)
            }
        }
        return nil
    }

    private func containsSend(_ effects: [PairingEffect], where match: (RemoteEnvelope.Payload) -> Bool) -> Bool {
        effects.contains { effect in
            if case .send(let payload) = effect { return match(payload) }
            return false
        }
    }

    // MARK: - Challenge

    @Test func peerConnectedIssuesChallengeNonce() {
        let coordinator = makeCoordinator()
        let nonce = challengeNonce(coordinator, peer: "iphone")
        #expect(nonce.count == 32)
        #expect(coordinator.sessionToken == nil)
    }

    // MARK: - First pairing (PIN path)

    @Test func correctPinEstablishesSessionAndTrustsDevice() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()

        let effects = coordinator.handlePinSubmit(
            pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone"
        )

        let established = establishedEffect(in: effects)
        #expect(established?.deviceID == Self.deviceID)
        #expect(established?.token == "token-1")
        #expect(coordinator.sessionToken == "token-1")
        #expect(coordinator.isAuthenticated("iphone"))
        #expect(store.added.count == 1)
        #expect(effects.contains { if case .closePinPanel = $0 { return true }; return false })
    }

    @Test func wrongPinIsRejectedWithAttemptsRemaining() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        _ = coordinator.pinManager.generate()

        let effects = coordinator.handlePinSubmit(
            pin: "0000-wrong", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone"
        )

        #expect(coordinator.sessionToken == nil)
        #expect(establishedEffect(in: effects) == nil)
        #expect(containsSend(effects) { if case .pinRejected(let left) = $0 { return left == 2 }; return false })
    }

    @Test func threeWrongPinsLockPairing() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        _ = coordinator.pinManager.generate()

        _ = coordinator.handlePinSubmit(pin: "bad1", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")
        _ = coordinator.handlePinSubmit(pin: "bad2", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")
        let effects = coordinator.handlePinSubmit(pin: "bad3", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        #expect(coordinator.pinManager.isLocked)
        #expect(containsSend(effects) { if case .pinLocked = $0 { return true }; return false })
    }

    // MARK: - Silent re-auth (HMAC path)

    @Test func trustedDeviceWithValidHmacEstablishesWithoutPin() {
        let coordinator = makeCoordinator()
        let secret = Data(repeating: 0x11, count: 32)
        store.secrets[Self.deviceID] = secret
        let nonce = challengeNonce(coordinator, peer: "iphone")

        let mac = HMAC<SHA256>.authenticationCode(for: nonce, using: SymmetricKey(data: secret))
        let effects = coordinator.handlePinSubmit(
            pin: "", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(mac), peer: "iphone"
        )

        #expect(establishedEffect(in: effects) != nil)
        #expect(coordinator.sessionToken == "token-1")
    }

    @Test func trustedDeviceWithInvalidHmacGetsResync() {
        let coordinator = makeCoordinator()
        store.secrets[Self.deviceID] = Data(repeating: 0x11, count: 32)
        _ = challengeNonce(coordinator, peer: "iphone")

        let effects = coordinator.handlePinSubmit(
            pin: "", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(repeating: 0, count: 32), peer: "iphone"
        )

        #expect(coordinator.sessionToken == nil)
        #expect(containsSend(effects) { if case .pinResyncRequired = $0 { return true }; return false })
        // Resync must issue a PIN for the fallback pairing.
        #expect(coordinator.pinManager.currentPIN != nil)
    }

    @Test func unknownDeviceSilentAuthGetsResync() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")

        let effects = coordinator.handlePinSubmit(
            pin: "", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(repeating: 0, count: 32), peer: "iphone"
        )

        #expect(coordinator.sessionToken == nil)
        #expect(containsSend(effects) { if case .pinResyncRequired = $0 { return true }; return false })
    }

    @Test func staleTrustEntryWithEmptySecretFallsBackToResync() {
        let coordinator = makeCoordinator()
        store.secrets[Self.deviceID] = Data() // trusted, but no usable secret
        _ = challengeNonce(coordinator, peer: "iphone")

        let effects = coordinator.handlePinSubmit(
            pin: "", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone"
        )

        #expect(coordinator.sessionToken == nil)
        #expect(containsSend(effects) { if case .pinResyncRequired = $0 { return true }; return false })
    }

    // MARK: - Nonce consumption

    @Test func replayedHmacSubmitAfterPairingDoesNotReestablish() {
        let coordinator = makeCoordinator()
        let secret = Data(repeating: 0x11, count: 32)
        store.secrets[Self.deviceID] = secret
        let nonce = challengeNonce(coordinator, peer: "iphone")
        let mac = HMAC<SHA256>.authenticationCode(for: nonce, using: SymmetricKey(data: secret))
        let submit = { self.makeReplay(coordinator, mac: Data(mac)) }

        let first = submit()
        #expect(establishedEffect(in: first) != nil)

        // The host would call updateSecret after the paired handshake; keep the
        // secret non-empty so the replay reaches the nonce guard rather than
        // falling through on the empty-secret stale-entry path.
        store.secrets[Self.deviceID] = secret

        // Same HMAC again: the nonce was consumed, so this must NOT mint a
        // second session or rotate the secret.
        let replay = submit()
        #expect(establishedEffect(in: replay) == nil)
        #expect(coordinator.sessionToken == "token-1")
    }

    @Test func trustedDeviceWithoutOutstandingChallengeGetsResync() {
        let coordinator = makeCoordinator()
        let secret = Data(repeating: 0x11, count: 32)
        store.secrets[Self.deviceID] = secret
        _ = challengeNonce(coordinator, peer: "iphone")
        coordinator.peerDisconnected("iphone") // clears the pending nonce

        // Valid secret but no live challenge to answer — must resync, not crash
        // or silently accept.
        let effects = coordinator.handlePinSubmit(
            pin: "", deviceID: Self.deviceID, deviceName: "iPhone", response: Data(repeating: 0, count: 32), peer: "iphone"
        )

        #expect(coordinator.sessionToken == nil)
        #expect(containsSend(effects) { if case .pinResyncRequired = $0 { return true }; return false })
    }

    private func makeReplay(_ coordinator: PairingCoordinator<String>, mac: Data) -> [PairingEffect] {
        coordinator.handlePinSubmit(
            pin: "", deviceID: Self.deviceID, deviceName: "iPhone", response: mac, peer: "iphone"
        )
    }

    // MARK: - Authorization

    @Test func authorizationIsTokenExactAndRequiresSession() {
        let coordinator = makeCoordinator()
        #expect(!coordinator.isAuthorized(presentedToken: "token-1")) // no session yet

        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        #expect(coordinator.isAuthorized(presentedToken: "token-1"))
        #expect(!coordinator.isAuthorized(presentedToken: "token-2"))
        #expect(!coordinator.isAuthorized(presentedToken: ""))
    }

    // MARK: - Lifecycle

    @Test func disconnectOfAuthenticatedPeerDropsSession() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        #expect(coordinator.peerDisconnected("iphone"))
        #expect(coordinator.sessionToken == nil)
        #expect(!coordinator.isAuthenticated("iphone"))
    }

    @Test func disconnectOfStrangerKeepsSession() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        #expect(!coordinator.peerDisconnected("other-phone"))
        #expect(coordinator.sessionToken == "token-1")
    }

    @Test func resetClearsSessionChallengesAndPin() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        coordinator.reset()

        #expect(coordinator.sessionToken == nil)
        #expect(coordinator.pinManager.currentPIN == nil)
        #expect(!coordinator.isAuthorized(presentedToken: "token-1"))
    }

    // MARK: - Peer-aware authorization (issue 1 regression)

    @Test func authorizedPeerWithCorrectTokenIsAccepted() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        #expect(coordinator.isAuthorized(presentedToken: "token-1", peer: "iphone"))
    }

    @Test func correctTokenFromDifferentPeerIsRejected() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        // Valid token replayed by a different peer must be refused.
        #expect(!coordinator.isAuthorized(presentedToken: "token-1", peer: "android"))
    }

    @Test func wrongTokenFromAuthenticatedPeerIsRejected() {
        let coordinator = makeCoordinator()
        _ = challengeNonce(coordinator, peer: "iphone")
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")

        #expect(!coordinator.isAuthorized(presentedToken: "wrong-token", peer: "iphone"))
    }

    @Test func nilSessionRejectsAnyPeer() {
        let coordinator = makeCoordinator()
        // No session established yet.
        #expect(!coordinator.isAuthorized(presentedToken: "token-1", peer: "iphone"))
    }

    // MARK: - Nonce entropy (issue 2)

    @Test func generatedNoncesAre32BytesAndDistinct() {
        let coordinator = PairingCoordinator<String>(pinManager: PinManager(), store: store)
        // Use the real makeNonce (CryptoKit) — not the deterministic test override.
        let nonce1 = coordinator.makeNonce()
        let nonce2 = coordinator.makeNonce()

        #expect(nonce1.count == 32)
        #expect(nonce2.count == 32)
        #expect(nonce1 != nonce2)
    }

    // MARK: - Kick policy

    @Test func kickSparesAuthenticatedAndActivePeers() {
        let coordinator = makeCoordinator(startingAt: Self.epoch)
        _ = challengeNonce(coordinator, peer: "iphone")

        // Just challenged — recent activity defers the kick.
        #expect(!coordinator.shouldKick("iphone", idleWindow: 65))

        // Idle past the window — kickable.
        coordinator.now = { Self.epoch.addingTimeInterval(120) }
        #expect(coordinator.shouldKick("iphone", idleWindow: 65))

        // Authenticated peers are never kicked.
        let pin = coordinator.pinManager.generate()
        _ = coordinator.handlePinSubmit(pin: pin, deviceID: Self.deviceID, deviceName: "iPhone", response: Data(), peer: "iphone")
        #expect(!coordinator.shouldKick("iphone", idleWindow: 65))
    }
}
