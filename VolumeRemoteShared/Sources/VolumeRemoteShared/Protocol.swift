import Foundation

public struct RemoteEnvelope: Codable, Sendable {
    public static let currentVersion = 1

    public let id: UUID
    public let payload: Payload
    /// iOS→Mac auth token. Set after pairing handshake; Mac rejects commands with wrong/nil token.
    public let sessionToken: String?
    public let protocolVersion: Int

    public init(id: UUID = UUID(), payload: Payload, sessionToken: String? = nil, protocolVersion: Int = currentVersion) {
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
