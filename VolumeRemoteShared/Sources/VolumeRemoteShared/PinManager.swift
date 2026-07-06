import Foundation
import Combine

@MainActor
public final class PinManager: ObservableObject {
    @Published public private(set) var currentPIN: String? = nil
    @Published public private(set) var isLocked: Bool = false
    @Published public private(set) var attemptsLeft: Int = 3
    public private(set) var expiresAt: Date?
    @Published public var displayDeviceName: String?

    public var now: () -> Date = { Date() }

    public init() {}

    public var isExpired: Bool { expiresAt.map { now() > $0 } ?? true }

    public func generate() -> String {
        let pin = String(format: "%04d", Int.random(in: 0...9999))
        currentPIN = pin
        expiresAt = now().addingTimeInterval(60)
        attemptsLeft = 3
        isLocked = false
        return pin
    }

    public func validate(_ input: String) -> Bool {
        guard !isLocked else { return false }
        guard !isExpired else {
            _ = generate()
            return false
        }
        guard let pin = currentPIN, input == pin else {
            attemptsLeft -= 1
            if attemptsLeft <= 0 {
                isLocked = true
                currentPIN = nil
                expiresAt = nil
            }
            return false
        }
        // correct — single-use: invalidate immediately
        currentPIN = nil
        expiresAt = nil
        return true
    }

    public func reset() {
        currentPIN = nil
        expiresAt = nil
        isLocked = false
        attemptsLeft = 3
        displayDeviceName = nil
    }
}
