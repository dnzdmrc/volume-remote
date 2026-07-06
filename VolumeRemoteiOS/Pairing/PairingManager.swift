import Foundation
import Security
import os

final class PairingManager {
    static let shared = PairingManager()
    private init() {}

    private let log = Logger(subsystem: "com.volumeremote", category: "PairingManager")

    // MARK: - Stable device identity

    private let deviceIDService = "com.volumeremote.device-id"
    private let deviceIDAccount = "myUUID"

    /// Stable for the install lifetime — cache it so every PIN submit doesn't
    /// re-read the Keychain.
    private var cachedDeviceID: UUID?

    var myDeviceID: UUID {
        if let cachedDeviceID { return cachedDeviceID }
        let id = loadOrCreateDeviceID()
        cachedDeviceID = id
        return id
    }

    private func loadOrCreateDeviceID() -> UUID {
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

    /// In-memory copy of the Keychain blob — first read and writes hit the
    /// Keychain, everything else is served from here.
    private var macsCache: [TrustedMac]?

    private func loadMacs() -> [TrustedMac] {
        if let macsCache { return macsCache }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: macsService,
            kSecAttrAccount: macsAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            macsCache = []
            return []
        }
        let macs = (try? JSONDecoder().decode([TrustedMac].self, from: data)) ?? []
        macsCache = macs
        return macs
    }

    private func saveMacs(_ macs: [TrustedMac]) {
        macsCache = macs
        let data: Data
        do {
            data = try JSONEncoder().encode(macs)
        } catch {
            // A silent miss here strands a stale secret in the Keychain and
            // the next HMAC re-auth dead-ends into resync — log loudly.
            log.fault("trust store encode failed: \(error.localizedDescription)")
            return
        }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: macsService,
            kSecAttrAccount: macsAccount,
        ]
        let update: [CFString: Any] = [kSecValueData: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        switch status {
        case errSecSuccess:
            break
        case errSecItemNotFound:
            var add = query
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            if addStatus != errSecSuccess {
                log.fault("trust store SecItemAdd failed: \(addStatus)")
            }
        default:
            log.fault("trust store SecItemUpdate failed: \(status)")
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
        macsCache = []
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: macsService,
            kSecAttrAccount: macsAccount,
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}
