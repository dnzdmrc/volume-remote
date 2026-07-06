import Foundation
import Testing
@testable import VolumeRemoteShared

@Suite struct PairingKickPolicyTests {
    private static let epoch = Date(timeIntervalSince1970: 1_000_000)

    @Test func kicksWhenNoActivityRecorded() {
        #expect(PairingKickPolicy.shouldKick(lastActivity: nil, now: Self.epoch, idleWindow: 65))
    }

    @Test func defersWhileActivityIsWithinWindow() {
        let last = Self.epoch
        #expect(!PairingKickPolicy.shouldKick(lastActivity: last, now: last.addingTimeInterval(1), idleWindow: 65))
        #expect(!PairingKickPolicy.shouldKick(lastActivity: last, now: last.addingTimeInterval(64.9), idleWindow: 65))
    }

    @Test func kicksOnceIdleForFullWindow() {
        let last = Self.epoch
        #expect(PairingKickPolicy.shouldKick(lastActivity: last, now: last.addingTimeInterval(65), idleWindow: 65))
        #expect(PairingKickPolicy.shouldKick(lastActivity: last, now: last.addingTimeInterval(300), idleWindow: 65))
    }

    @Test func freshSubmitResetsIdleClock() {
        let challenge = Self.epoch
        let submit = challenge.addingTimeInterval(64)
        // 65 s after the challenge, but only 1 s after the submit — must not kick.
        #expect(!PairingKickPolicy.shouldKick(lastActivity: submit, now: challenge.addingTimeInterval(65), idleWindow: 65))
    }
}
