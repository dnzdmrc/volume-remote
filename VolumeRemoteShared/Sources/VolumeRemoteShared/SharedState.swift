import Foundation

public struct SharedState: Codable, Sendable {
    public enum ConnectionState: String, Codable, Sendable {
        case disconnected, connecting, connected
    }

    public let volume: Int
    public let muted: Bool
    public let connectionState: ConnectionState
    public let isPlaying: Bool
    public let deviceName: String
    public let lastUpdated: Date

    public init(
        volume: Int,
        muted: Bool,
        connectionState: ConnectionState,
        isPlaying: Bool,
        deviceName: String,
        lastUpdated: Date = Date()
    ) {
        self.volume = volume
        self.muted = muted
        self.connectionState = connectionState
        self.isPlaying = isPlaying
        self.deviceName = deviceName
        self.lastUpdated = lastUpdated
    }

    public static let appGroupID = "group.com.volumeremote.shared"
    public static let stateFileName = "SharedState.json"

    public static var disconnectedPlaceholder: SharedState {
        SharedState(
            volume: 0, muted: false, connectionState: .disconnected,
            isPlaying: false, deviceName: "Mac", lastUpdated: .distantPast
        )
    }

    public static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    public static func stateFileURL() -> URL? {
        containerURL()?.appendingPathComponent(stateFileName)
    }

    public static func read() -> SharedState? {
        guard let url = stateFileURL(),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SharedState.self, from: data)
    }
}
