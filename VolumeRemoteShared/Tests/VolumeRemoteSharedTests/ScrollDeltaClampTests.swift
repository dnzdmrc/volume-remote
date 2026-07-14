import Testing
@testable import VolumeRemoteShared

@Suite struct ScrollDeltaClampTests {

    // MARK: - Non-finite inputs → nil

    @Test func nanReturnsNil() {
        #expect(ScrollDeltaClamp.clamp(Float.nan) == nil)
    }

    @Test func positiveInfinityReturnsNil() {
        #expect(ScrollDeltaClamp.clamp(Float.infinity) == nil)
    }

    @Test func negativeInfinityReturnsNil() {
        #expect(ScrollDeltaClamp.clamp(-Float.infinity) == nil)
    }

    // MARK: - Sign inversion

    @Test func positiveDyNegatesCorrectly() {
        #expect(ScrollDeltaClamp.clamp(10) == -10)
    }

    @Test func negativeDyNegatesCorrectly() {
        #expect(ScrollDeltaClamp.clamp(-10) == 10)
    }

    @Test func zeroRemainsZero() {
        #expect(ScrollDeltaClamp.clamp(0) == 0)
    }

    // MARK: - Normal range

    @Test func smallPositiveDelta() {
        #expect(ScrollDeltaClamp.clamp(3) == -3)
    }

    @Test func smallNegativeDelta() {
        #expect(ScrollDeltaClamp.clamp(-7) == 7)
    }

    // MARK: - Clamping at ±1 000 000 boundary

    @Test func largePositiveDyClampedToNegativeLimit() {
        // dy >> 1_000_000 should clamp to -1_000_000, not trap
        #expect(ScrollDeltaClamp.clamp(3e9) == -1_000_000)
    }

    @Test func largeNegativeDyClampedToPositiveLimit() {
        // dy << -1_000_000 should clamp to +1_000_000, not trap
        #expect(ScrollDeltaClamp.clamp(-3e9) == 1_000_000)
    }

    // MARK: - Near-Int32 boundary: must not trap

    @Test func dyNearNegativeInt32MaxDoesNotTrap() {
        // Float(-2^31) = -2147483648.0 → negated = 2147483648, clamped to 1_000_000
        let result = ScrollDeltaClamp.clamp(-2_147_483_648)
        #expect(result == 1_000_000)
    }

    @Test func dyNearPositiveInt32MaxDoesNotTrap() {
        // Float(Int32.max) rounds up to 2147483648.0; negated and clamped to -1_000_000
        let result = ScrollDeltaClamp.clamp(Float(Int32.max))
        #expect(result == -1_000_000)
    }
}
