import Foundation

public struct RemoteEnvelope: Codable, Sendable {
    public static let currentVersion = 3

    public let id: UUID
    public let payload: Payload
    /// iOS→Mac auth token. Set after pairing handshake; Mac rejects commands with wrong/nil token.
    public let sessionToken: String?
    public let protocolVersion: Int

    public init(id: UUID = UUID(), payload: Payload, sessionToken: String? = nil, protocolVersion: Int = 1) {
        self.id = id
        self.payload = payload
        self.sessionToken = sessionToken
        self.protocolVersion = protocolVersion
    }

    private enum CodingKeys: String, CodingKey {
        case id, payload, sessionToken, protocolVersion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        payload = try c.decode(Payload.self, forKey: .payload)
        sessionToken = try c.decodeIfPresent(String.self, forKey: .sessionToken)
        protocolVersion = try c.decodeIfPresent(Int.self, forKey: .protocolVersion) ?? 1
    }

    public enum Payload: Codable, Sendable {
        case command(RemoteCommand)
        case volumeState(VolumeState)
        case ack(CommandAck)
        case error(RemoteError)
        /// Mac→iOS: delivers the session token immediately after accepting a pairing request.
        case paired(sessionToken: String)
        case diagnosticsReport(MacDiagnosticsReport)
        case runningApps([RunningApp])
    }
}

public enum RemoteCommand: Codable, Sendable {
    case volumeGet
    case volumeSet(value: Int)
    case volumeAdjust(delta: Int)
    case volumeToggleMute
    case mediaPlay
    case mediaPause
    case mediaTogglePlayPause
    case ping
    case diagnosticsGet
    case keyCode(code: Int, modifiers: Int)
    case runningAppsGet
    case appActivate(bundleID: String)
    case appQuit(bundleID: String)

    /// Minimum protocol version a peer must support to handle this command.
    /// Senders use this to stamp the envelope; receivers reject envelopes above their currentVersion.
    public var requiredProtocolVersion: Int {
        switch self {
        case .diagnosticsGet: return 2
        case .keyCode, .runningAppsGet, .appActivate, .appQuit: return 3
        default: return 1
        }
    }
}

public struct VolumeState: Codable, Sendable {
    public let volume: Int
    public let muted: Bool
    public let isPlaying: Bool

    public init(volume: Int, muted: Bool, isPlaying: Bool = false) {
        self.volume = volume
        self.muted = muted
        self.isPlaying = isPlaying
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        volume    = try c.decode(Int.self,  forKey: .volume)
        muted     = try c.decode(Bool.self, forKey: .muted)
        isPlaying = try c.decodeIfPresent(Bool.self, forKey: .isPlaying) ?? false
    }
}

public struct CommandAck: Codable, Sendable {
    public let commandId: UUID
    public let success: Bool

    public init(commandId: UUID, success: Bool) {
        self.commandId = commandId
        self.success = success
    }
}

public struct RemoteError: Codable, Sendable {
    public let commandId: UUID?
    public let message: String

    public init(commandId: UUID? = nil, message: String) {
        self.commandId = commandId
        self.message = message
    }
}

public struct MacDiagnosticsReport: Codable, Sendable {
    public let macModel: String
    public let macSystemVersion: String
    public let macAppMemoryMB: UInt64
    public let macAppCPUPercent: Double
    public let macPhysicalMemoryMB: UInt64
    public let macThermalState: ThermalState
    public let macProcessorCount: Int
    public let macUptimeSeconds: Double
    public let macAppUptimeSeconds: Double
    public let macConnectedPeerCount: Int
    public let macCollectedAt: Date

    public init(
        macModel: String,
        macSystemVersion: String,
        macAppMemoryMB: UInt64,
        macAppCPUPercent: Double,
        macPhysicalMemoryMB: UInt64,
        macThermalState: ThermalState,
        macProcessorCount: Int,
        macUptimeSeconds: Double,
        macAppUptimeSeconds: Double,
        macConnectedPeerCount: Int,
        macCollectedAt: Date
    ) {
        self.macModel = macModel
        self.macSystemVersion = macSystemVersion
        self.macAppMemoryMB = macAppMemoryMB
        self.macAppCPUPercent = macAppCPUPercent
        self.macPhysicalMemoryMB = macPhysicalMemoryMB
        self.macThermalState = macThermalState
        self.macProcessorCount = macProcessorCount
        self.macUptimeSeconds = macUptimeSeconds
        self.macAppUptimeSeconds = macAppUptimeSeconds
        self.macConnectedPeerCount = macConnectedPeerCount
        self.macCollectedAt = macCollectedAt
    }

    public enum ThermalState: String, Codable, Sendable {
        case nominal, fair, serious, critical
    }
}

public struct RunningApp: Codable, Sendable, Identifiable {
    public let bundleID: String
    public let name: String
    public let isActive: Bool

    public var id: String { bundleID }

    public init(bundleID: String, name: String, isActive: Bool) {
        self.bundleID = bundleID
        self.name = name
        self.isActive = isActive
    }
}
