import Foundation
import Security
import os
import VolumeRemoteShared

struct TrustedDevice: Codable {
    let deviceID: UUID
    let deviceName: String
    let pairedAt: Date
    var wifiMACAddress: String?
    var sharedSecret: Data

    enum CodingKeys: String, CodingKey {
        case deviceID, deviceName, pairedAt, wifiMACAddress, sharedSecret
    }

    init(deviceID: UUID, deviceName: String, pairedAt: Date, wifiMACAddress: String? = nil, sharedSecret: Data = Data()) {
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.pairedAt = pairedAt
        self.wifiMACAddress = wifiMACAddress
        self.sharedSecret = sharedSecret
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        deviceID = try c.decode(UUID.self, forKey: .deviceID)
        deviceName = try c.decode(String.self, forKey: .deviceName)
        pairedAt = try c.decode(Date.self, forKey: .pairedAt)
        wifiMACAddress = try c.decodeIfPresent(String.self, forKey: .wifiMACAddress)
        sharedSecret = try c.decodeIfPresent(Data.self, forKey: .sharedSecret) ?? Data()
    }
}

final class TrustedDeviceStore {
    static let shared = TrustedDeviceStore()
    private init() {}

    private let service = "com.volumeremote.trusted-devices"
    private let account = "devices"
    private let log = Logger(subsystem: "com.volumeremote", category: "TrustedDeviceStore")

    /// In-memory copy of the Keychain blob. Every read used to hit the
    /// Keychain (5–6 times per pairing event, on the main actor); now only
    /// the first read and each write do.
    private var cache: [TrustedDevice]?

    private func load() -> [TrustedDevice] {
        if let cache { return cache }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            cache = []
            return []
        }
        let devices = (try? JSONDecoder().decode([TrustedDevice].self, from: data)) ?? []
        cache = devices
        return devices
    }

    // Returns true on success and updates cache; false on failure (cache unchanged).
    // Cache must only reflect what is durable in the Keychain — setting it before
    // a successful write causes the in-process view to diverge from persisted state
    // when the Keychain write fails (e.g. device locked, full disk).
    @discardableResult
    private func save(_ devices: [TrustedDevice]) -> Bool {
        let data: Data
        do {
            data = try JSONEncoder().encode(devices)
        } catch {
            log.fault("trust store encode failed: \(error.localizedDescription)")
            return false
        }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
        let update: [CFString: Any] = [kSecValueData: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        switch status {
        case errSecSuccess:
            cache = devices
            return true
        case errSecItemNotFound:
            var add = query
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            if addStatus != errSecSuccess {
                log.fault("trust store SecItemAdd failed: \(addStatus)")
                return false
            }
            cache = devices
            return true
        default:
            log.fault("trust store SecItemUpdate failed: \(status)")
            return false
        }
    }

    func isTrusted(_ deviceID: UUID) -> Bool {
        load().contains { $0.deviceID == deviceID }
    }

    func device(for deviceID: UUID) -> TrustedDevice? {
        load().first { $0.deviceID == deviceID }
    }

    func add(_ device: TrustedDevice) {
        var devices = load()
        devices.removeAll { $0.deviceID == device.deviceID }
        devices.append(device)
        if !save(devices) {
            log.error("add: failed to persist device \(device.deviceID)")
        }
    }

    func updateMAC(_ mac: String?, for deviceID: UUID) {
        var devices = load()
        guard let idx = devices.firstIndex(where: { $0.deviceID == deviceID }) else { return }
        devices[idx].wifiMACAddress = mac
        if !save(devices) {
            log.error("updateMAC: failed to persist for device \(deviceID)")
        }
    }

    func updateSecret(_ secret: Data, for deviceID: UUID) {
        var devices = load()
        guard let idx = devices.firstIndex(where: { $0.deviceID == deviceID }) else { return }
        devices[idx].sharedSecret = secret
        if !save(devices) {
            log.error("updateSecret: failed to persist for device \(deviceID)")
        }
    }

    func removeAll() {
        cache = []
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}

// The narrow face PairingCoordinator sees — keeps TrustedDevice and the
// Keychain plumbing out of the shared package.
extension TrustedDeviceStore: TrustedDeviceStoring {
    func sharedSecret(for deviceID: UUID) -> Data? {
        device(for: deviceID)?.sharedSecret
    }

    func addTrusted(deviceID: UUID, deviceName: String, pairedAt: Date) {
        add(TrustedDevice(deviceID: deviceID, deviceName: deviceName, pairedAt: pairedAt))
    }
}
