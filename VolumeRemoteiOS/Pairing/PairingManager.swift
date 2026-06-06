import Foundation
import Security

final class PairingManager {
    static let shared = PairingManager()
    private init() {}

    // MARK: - Stable device identity

    private let deviceIDService = "com.volumeremote.device-id"
    private let deviceIDAccount = "myUUID"

    var myDeviceID: UUID {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: deviceIDService,
            kSecAttrAccount: deviceIDAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let data = result as? Data,
           let uuidString = String(data: data, encoding: .utf8),
           let uuid = UUID(uuidString: uuidString) {
            return uuid
        }
        let new = UUID()
        guard let data = new.uuidString.data(using: .utf8) else { return new }
        let add: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: deviceIDService,
            kSecAttrAccount: deviceIDAccount,
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        _ = SecItemAdd(add as CFDictionary, nil)
        return new
    }

    // MARK: - Per-Mac trust store

    struct TrustedMac: Codable {
        let macID: UUID
        var peerDisplayName: String
        var wifiMACAddress: String?
        var pairedAt: Date
        var sharedSecret: Data

        init(macID: UUID, peerDisplayName: String, wifiMACAddress: String? = nil, pairedAt: Date, sharedSecret: Data = Data()) {
            self.macID = macID
            self.peerDisplayName = peerDisplayName
            self.wifiMACAddress = wifiMACAddress
            self.pairedAt = pairedAt
            self.sharedSecret = sharedSecret
        }
    }

    private let macsService = "com.volumeremote.trusted-macs"
    private let macsAccount = "macs"

    private func loadMacs() -> [TrustedMac] {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: macsService,
            kSecAttrAccount: macsAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return [] }
        return (try? JSONDecoder().decode([TrustedMac].self, from: data)) ?? []
    }

    private func saveMacs(_ macs: [TrustedMac]) {
        guard let data = try? JSONEncoder().encode(macs) else { return }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: macsService,
            kSecAttrAccount: macsAccount,
        ]
        let update: [CFString: Any] = [kSecValueData: data]
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            _ = SecItemAdd(add as CFDictionary, nil)
        }
    }

    func isTrusted(macID: UUID) -> Bool {
        loadMacs().contains { $0.macID == macID }
    }

    func trustedMac(forDisplayName name: String) -> TrustedMac? {
        loadMacs().first { $0.peerDisplayName == name }
    }

    func save(_ mac: TrustedMac) {
        var macs = loadMacs()
        macs.removeAll { $0.macID == mac.macID }
        macs.append(mac)
        saveMacs(macs)
    }

    func updateMAC(_ mac: String?, for macID: UUID) {
        var macs = loadMacs()
        guard let idx = macs.firstIndex(where: { $0.macID == macID }) else { return }
        macs[idx].wifiMACAddress = mac
        saveMacs(macs)
    }

    func updateDisplayName(_ name: String, for macID: UUID) {
        var macs = loadMacs()
        guard let idx = macs.firstIndex(where: { $0.macID == macID }) else { return }
        macs[idx].peerDisplayName = name
        saveMacs(macs)
    }

    func updateSecret(_ secret: Data, for macID: UUID) {
        var macs = loadMacs()
        guard let idx = macs.firstIndex(where: { $0.macID == macID }) else { return }
        macs[idx].sharedSecret = secret
        saveMacs(macs)
    }

    func clearSecret(for macID: UUID) {
        updateSecret(Data(), for: macID)
    }

    func sharedSecret(for macID: UUID) -> Data? {
        let s = loadMacs().first { $0.macID == macID }?.sharedSecret
        guard let s, !s.isEmpty else { return nil }
        return s
    }

    func macAddress(for macID: UUID) -> String? {
        loadMacs().first { $0.macID == macID }?.wifiMACAddress
    }

    func anyStoredMACAddress() -> String? {
        loadMacs().compactMap(\.wifiMACAddress).first
    }

    func removeAll() {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: macsService,
            kSecAttrAccount: macsAccount,
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}
