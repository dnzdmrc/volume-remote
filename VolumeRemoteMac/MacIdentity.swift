import Foundation
import Security
import os

final class MacIdentity {
    static let shared = MacIdentity()
    private init() {}

    private let service = "com.volumeremote.mac-id"
    private let account = "myUUID"
    private let log = Logger(subsystem: "com.volumeremote", category: "MacIdentity")

    // In-process cache: avoids repeated Keychain round-trips and prevents
    // identity drift when SecItemAdd fails (which would silently return a
    // different UUID each time without a cache).
    private var _cachedID: UUID?

    var macID: UUID {
        if let cached = _cachedID { return cached }
        let resolved = loadOrCreate()
        _cachedID = resolved
        return resolved
    }

    private func loadOrCreate() -> UUID {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let data = result as? Data,
           let str = String(data: data, encoding: .utf8),
           let uuid = UUID(uuidString: str) { return uuid }

        let new = UUID()
        guard let data = new.uuidString.data(using: .utf8) else { return new }
        let add: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemAdd(add as CFDictionary, nil)
        if status != errSecSuccess {
            log.error("MacIdentity SecItemAdd failed: \(status) — identity will be ephemeral this session")
        }
        return new
    }
}
