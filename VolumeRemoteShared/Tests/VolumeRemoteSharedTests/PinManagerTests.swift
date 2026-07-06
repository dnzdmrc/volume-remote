import Foundation
import Testing
@testable import VolumeRemoteShared

@Suite @MainActor struct PinManagerTests {
    private nonisolated static let epoch = Date(timeIntervalSince1970: 1_000_000)

    private func makeManager(startingAt date: Date = epoch) -> PinManager {
        let manager = PinManager()
        manager.now = { date }
        return manager
    }

    @Test func expiredWhenNoPinGenerated() {
        let manager = makeManager()
        #expect(manager.isExpired)
        #expect(manager.currentPIN == nil)
    }

    @Test func generateProducesFourDigitPinWithFreshState() {
        let manager = makeManager()
        let pin = manager.generate()
        #expect(pin.count == 4)
        #expect(pin.allSatisfy { $0.isNumber })
        #expect(manager.currentPIN == pin)
        #expect(manager.attemptsLeft == 3)
        #expect(!manager.isLocked)
        #expect(manager.expiresAt == Self.epoch.addingTimeInterval(60))
        #expect(!manager.isExpired)
    }

    @Test func correctPinValidatesOnceOnly() {
        let manager = makeManager()
        let pin = manager.generate()
        #expect(manager.validate(pin))
        // single-use: same PIN must not validate twice
        #expect(!manager.validate(pin))
    }

    @Test func wrongPinDecrementsAttemptsAndLocksAfterThree() {
        let manager = makeManager()
        let pin = manager.generate()
        let wrong = pin == "0000" ? "0001" : "0000"

        #expect(!manager.validate(wrong))
        #expect(manager.attemptsLeft == 2)
        #expect(!manager.validate(wrong))
        #expect(manager.attemptsLeft == 1)
        #expect(!manager.validate(wrong))
        #expect(manager.attemptsLeft == 0)
        #expect(manager.isLocked)
        #expect(manager.currentPIN == nil)
        // even the previously-correct PIN is rejected once locked
        #expect(!manager.validate(pin))
        #expect(manager.isLocked)
    }

    @Test func expiredPinRejectsAndRegenerates() {
        var current = Self.epoch
        let manager = PinManager()
        manager.now = { current }
        let pin = manager.generate()

        current = Self.epoch.addingTimeInterval(61)
        #expect(manager.isExpired)
        #expect(!manager.validate(pin))
        // a fresh PIN was regenerated: non-nil, full attempts, expiry 60s from the new now
        // (not asserting inequality with the old PIN — 4 digits collide 1 in 10_000)
        #expect(manager.currentPIN != nil)
        #expect(manager.attemptsLeft == 3)
        #expect(manager.expiresAt == current.addingTimeInterval(60))
        #expect(!manager.isExpired)
    }

    @Test func validateWhileLockedDoesNotUnlock() {
        let manager = makeManager()
        let pin = manager.generate()
        let wrong = pin == "0000" ? "0001" : "0000"
        for _ in 0..<3 { _ = manager.validate(wrong) }
        #expect(manager.isLocked)

        #expect(!manager.validate(wrong))
        #expect(!manager.validate(pin))
        #expect(manager.isLocked)
        #expect(manager.attemptsLeft == 0)
        #expect(manager.currentPIN == nil)
    }

    @Test func resetClearsAllState() {
        let manager = makeManager()
        let pin = manager.generate()
        manager.displayDeviceName = "Deniz's iPhone"
        let wrong = pin == "0000" ? "0001" : "0000"
        for _ in 0..<3 { _ = manager.validate(wrong) }
        #expect(manager.isLocked)

        manager.reset()
        #expect(!manager.isLocked)
        #expect(manager.currentPIN == nil)
        #expect(manager.attemptsLeft == 3)
        #expect(manager.expiresAt == nil)
        #expect(manager.displayDeviceName == nil)
        #expect(manager.isExpired)
    }
}
