import Foundation
import Security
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

    private func load() -> [TrustedDevice] {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return [] }
        return (try? JSONDecoder().decode([TrustedDevice].self, from: data)) ?? []
    }

    private func save(_ devices: [TrustedDevice]) {
        guard let data = try? JSONEncoder().encode(devices) else { return }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
        let update: [CFString: Any] = [kSecValueData: data]
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            _ = SecItemAdd(add as CFDictionary, nil)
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
        save(devices)
    }

    func updateMAC(_ mac: String?, for deviceID: UUID) {
        var devices = load()
        guard let idx = devices.firstIndex(where: { $0.deviceID == deviceID }) else { return }
        devices[idx].wifiMACAddress = mac
        save(devices)
    }

    func updateSecret(_ secret: Data, for deviceID: UUID) {
        var devices = load()
        guard let idx = devices.firstIndex(where: { $0.deviceID == deviceID }) else { return }
        devices[idx].sharedSecret = secret
        save(devices)
    }

    func removeAll() {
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
