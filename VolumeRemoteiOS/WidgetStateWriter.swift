import Foundation
import WidgetKit
import Darwin
import VolumeRemoteShared
import os

private let wsLog = Logger(subsystem: "com.volumeremote.debug", category: "widgetwrite")

enum WidgetStateWriter {
    // Tracks the last values that triggered a WidgetKit reload.
    private static var lastReloadedVolume: Int?
    private static var lastReloadedMuted: Bool?
    private static var lastReloadedPlaying: Bool?
    private static var lastReloadedConnection: SharedState.ConnectionState?
    private static var lastReloadedDevice: String?

    static func write(_ state: SharedState) {
        guard let url = SharedState.stateFileURL() else {
            wsLog.error("containerURL is NIL in app process — app group unavailable")
            return
        }
        guard let data = try? JSONEncoder().encode(state) else { return }
        // Always persist the updated state (keeps lastUpdated fresh for SmallStatusWidget).
        do {
            try data.write(to: url, options: .atomic)
            wsLog.log("wrote conn=\(state.connectionState.rawValue, privacy: .public) vol=\(state.volume) path=\(url.path, privacy: .public)")
        } catch {
            wsLog.error("write FAILED: \(error.localizedDescription, privacy: .public)")
        }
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

enum WakeOnLAN {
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
