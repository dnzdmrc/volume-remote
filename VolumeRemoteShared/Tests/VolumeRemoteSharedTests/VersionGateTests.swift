import Foundation
import Testing
@testable import VolumeRemoteShared

/// Tests for RemoteEnvelope.commandVersionViolation() — the per-command version
/// gate that Transport.swift uses on both receive paths.
@Suite struct VersionGateTests {

    // MARK: - Compliant envelopes (expect nil)

    @Test func v1EnvelopeWithV1Command_noViolation() {
        let env = RemoteEnvelope(id: UUID(), payload: .command(.volumeGet), sessionToken: nil, protocolVersion: 1)
        #expect(env.commandVersionViolation() == nil)
    }

    @Test func v1EnvelopeWithAnotherV1Command_noViolation() {
        let env = RemoteEnvelope(id: UUID(), payload: .command(.ping), sessionToken: nil, protocolVersion: 1)
        #expect(env.commandVersionViolation() == nil)
    }

    @Test func claimedVersionEqualToRequired_noViolation() {
        // wakeDisplay requires v7; envelope claims exactly v7 — compliant.
        let env = RemoteEnvelope(id: UUID(), payload: .command(.wakeDisplay), sessionToken: nil, protocolVersion: 7)
        #expect(env.commandVersionViolation() == nil)
    }

    @Test func claimedVersionHigherThanRequired_noViolation() {
        // wakeDisplay requires v7; envelope claims v10 — overclaiming is fine, not a violation.
        let env = RemoteEnvelope(id: UUID(), payload: .command(.wakeDisplay), sessionToken: nil, protocolVersion: 10)
        #expect(env.commandVersionViolation() == nil)
    }

    @Test func nonCommandPayload_alwaysNil() {
        // The gate only applies to command payloads; server responses are never subject to it.
        let env = RemoteEnvelope(id: UUID(), payload: .volumeState(VolumeState(volume: 50, muted: false)), sessionToken: nil, protocolVersion: 1)
        #expect(env.commandVersionViolation() == nil)
    }

    // MARK: - Violations (expect non-nil)

    @Test func v1EnvelopeCarryingV7Command_returnsViolation() {
        // wakeDisplay requires v7; envelope claims v1 — must be caught.
        let env = RemoteEnvelope(id: UUID(), payload: .command(.wakeDisplay), sessionToken: nil, protocolVersion: 1)
        let v = env.commandVersionViolation()
        #expect(v?.claimed == 1)
        #expect(v?.required == 7)
    }

    @Test func boundaryCase_oneBelowRequired_returnsViolation() {
        // mediaRewindTen requires v6; v5 claimed — exactly one below, must reject.
        let env = RemoteEnvelope(id: UUID(), payload: .command(.mediaRewindTen), sessionToken: nil, protocolVersion: 5)
        let v = env.commandVersionViolation()
        #expect(v?.claimed == 5)
        #expect(v?.required == 6)
    }
}
