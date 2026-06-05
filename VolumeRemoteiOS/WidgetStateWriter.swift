import Foundation
import WidgetKit
import Darwin
import Security
import VolumeRemoteShared

enum WidgetStateWriter {
    // Tracks the last values that triggered a WidgetKit reload.
    private static var lastReloadedVolume: Int?
    private static var lastReloadedMuted: Bool?
    private static var lastReloadedPlaying: Bool?
    private static var lastReloadedConnection: SharedState.ConnectionState?
    private static var lastReloadedDevice: String?

    static func write(_ state: SharedState) {
        guard let url = SharedState.stateFileURL() else { return }
        guard let data = try? JSONEncoder().encode(state) else { return }
        // Always persist the updated state (keeps lastUpdated fresh for SmallStatusWidget).
        try? data.write(to: url, options: .atomic)
        // Only reload timelines when observable fields actually changed; unchanged keepalive writes only refresh lastUpdated.
        let changed = state.volume != lastReloadedVolume
            || state.muted != lastReloadedMuted
            || state.isPlaying != lastReloadedPlaying
            || state.connectionState != lastReloadedConnection
            || state.deviceName != lastReloadedDevice
        guard changed else {
            return
        }
        lastReloadedVolume = state.volume
        lastReloadedMuted = state.muted
        lastReloadedPlaying = state.isPlaying
        lastReloadedConnection = state.connectionState
        lastReloadedDevice = state.deviceName
        WidgetCenter.shared.reloadAllTimelines()
    }
}

private let kWoLPort: UInt16 = 9
private let kWoLKeychainService = "com.volumeremote.wol"
private let kWoLKeychainAccount = "macWiFiMACAddress"

enum WakeOnLAN {
    static func saveMACAddress(_ mac: String) {
        guard let data = mac.data(using: .utf8) else { return }
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: kWoLKeychainService,
            kSecAttrAccount: kWoLKeychainAccount,
        ]
        let update: [CFString: Any] = [kSecValueData: data]
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            _ = SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func loadMACAddress() -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: kWoLKeychainService,
            kSecAttrAccount: kWoLKeychainAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Sends a WoL magic packet to 255.255.255.255:9.
    /// Mac must have "Wake for network access" enabled (System Settings → Battery → Options).
    static func send(macAddress: String) {
        let hexParts = macAddress.components(separatedBy: ":").compactMap { UInt8($0, radix: 16) }
        guard hexParts.count == 6 else { return }

        var packet = Data(repeating: 0xFF, count: 6)
        for _ in 0..<16 { packet.append(contentsOf: hexParts) }

        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { return }
        defer { close(sock) }

        var enable: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &enable, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = kWoLPort.bigEndian
        addr.sin_addr.s_addr = INADDR_BROADCAST

        withUnsafeBytes(of: &addr) { addrBytes in
            packet.withUnsafeBytes { pktBytes in
                _ = sendto(sock, pktBytes.baseAddress!, packet.count, 0,
                           addrBytes.baseAddress!.assumingMemoryBound(to: sockaddr.self),
                           socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }
}
