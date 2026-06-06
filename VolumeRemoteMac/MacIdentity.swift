import Foundation
import Security

final class MacIdentity {
    static let shared = MacIdentity()
    private init() {}

    private let service = "com.volumeremote.mac-id"
    private let account = "myUUID"

    var macID: UUID {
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
        _ = SecItemAdd(add as CFDictionary, nil)
        return new
    }
}
