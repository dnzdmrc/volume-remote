import Foundation

public struct RemoteEnvelope: Codable, Sendable {
    public let id: UUID
    public let payload: Payload

    public init(id: UUID = UUID(), payload: Payload) {
        self.id = id
        self.payload = payload
    }

    public enum Payload: Codable, Sendable {
        case command(RemoteCommand)
        case volumeState(VolumeState)
        case ack(CommandAck)
        case error(RemoteError)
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

    public init(volume: Int, muted: Bool) {
        self.volume = volume
        self.muted = muted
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
