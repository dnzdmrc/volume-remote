import Foundation
import Combine

@MainActor
final class PinManager: ObservableObject {
    @Published private(set) var currentPIN: String? = nil
    @Published private(set) var isLocked: Bool = false
    @Published private(set) var attemptsLeft: Int = 3
    private(set) var expiresAt: Date?
    @Published var displayDeviceName: String?

    var isExpired: Bool { expiresAt.map { Date() > $0 } ?? true }

    func generate() -> String {
        let pin = String(format: "%04d", Int.random(in: 0...9999))
        currentPIN = pin
        expiresAt = Date().addingTimeInterval(60)
        attemptsLeft = 3
        isLocked = false
        return pin
    }

    func validate(_ input: String) -> Bool {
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

    func reset() {
        currentPIN = nil
        expiresAt = nil
        isLocked = false
        attemptsLeft = 3
        displayDeviceName = nil
    }
}
