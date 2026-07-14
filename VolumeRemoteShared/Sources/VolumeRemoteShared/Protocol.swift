import Foundation
import CryptoKit

public struct BrandColor: Sendable {
    public let r: Double
    public let g: Double
    public let b: Double
}

public enum AppTarget: String, Codable, Sendable, CaseIterable {
    case youtube, prime, hbo, netflix, disney, fullscreen

    public var displayName: String {
        switch self {
        case .youtube:    return "YouTube"
        case .prime:      return "Prime"
        case .hbo:        return "HBO Max"
        case .netflix:    return "Netflix"
        case .disney:     return "Disney+"
        case .fullscreen: return "Fullscreen"
        }
    }

    public var keyLabel: String {
        switch self {
        case .youtube:    return "⌘3"
        case .prime:      return "⌘5"
        case .hbo:        return "⌘6"
        case .netflix:    return "⌘7"
        case .disney:     return "⌘8"
        case .fullscreen: return "F"
        }
    }

    public var brandColor: BrandColor {
        switch self {
        case .youtube:    return BrandColor(r: 1.0,  g: 0.0,  b: 0.0)
        case .prime:      return BrandColor(r: 0.0,  g: 0.61, b: 0.87)
        case .hbo:        return BrandColor(r: 0.50, g: 0.22, b: 0.74)
        case .netflix:    return BrandColor(r: 0.90, g: 0.09, b: 0.09)
        case .disney:     return BrandColor(r: 0.05, g: 0.27, b: 0.78)
        case .fullscreen: return BrandColor(r: 0.38, g: 0.76, b: 0.58)
        }
    }
}

public struct RemoteEnvelope: Codable, Sendable {
    /// Wire protocol version history:
    ///
    /// | Version | Introduced |
    /// |---------|------------|
    /// | 1    | Envelope versioning; baseline commands (volume get/set/adjust/mute, media play/pause/toggle, ping) |
    /// | 2    | diagnosticsGet / diagnosticsReport |
    /// | 3    | keyCode, runningAppsGet, appActivate, appQuit |
    /// | 4    | appLaunch |
    /// | 5    | Trackpad: cursorMove, cursorLeftClick, cursorRightClick, cursorScroll, typeText |
    /// | 6    | mediaRewindTen, mediaForwardTen |
    /// | 7    | wakeDisplay |
    /// | 8–10 | Reserved during PIN pairing development — the commit that added macInfo and the
    ///          pinChallenge/pinSubmit/pinAccepted/pinRejected/pinLocked/pinResyncRequired payloads
    ///          bumped 6→10 in one step; no command gates above 7 |
    /// | 11   | Mutual authentication: paired() now carries serverProof — HMAC-SHA256 over the
    ///          pairing transcript (nonce ‖ deviceID ‖ macID ‖ protocolVersion). Both sides
    ///          ship together; no compat shims required. |
    public static let currentVersion = 11

    public let id: UUID
    public let payload: Payload
    /// iOS→Mac auth token. Set after pairing handshake; Mac rejects commands with wrong/nil token.
    public let sessionToken: String?
    public let protocolVersion: Int

    /// Convenience init: derives protocolVersion from the payload.
    /// For command payloads uses the command's requiredProtocolVersion;
    /// for all other payloads (pairing, responses) uses currentVersion.
    /// This is the correct call site for all production code.
    public init(id: UUID = UUID(), payload: Payload, sessionToken: String? = nil) {
        self.id = id
        self.payload = payload
        self.sessionToken = sessionToken
        if case .command(let cmd) = payload {
            self.protocolVersion = cmd.requiredProtocolVersion
        } else {
            self.protocolVersion = RemoteEnvelope.currentVersion
        }
    }

    /// Explicit-version init for test fixtures and wire-simulation that need to
    /// produce envelopes with a specific (possibly understamped) version.
    public init(id: UUID = UUID(), payload: Payload, sessionToken: String? = nil, protocolVersion: Int) {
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

    /// Returns `(claimed, required)` when the envelope's `protocolVersion` is
    /// lower than the minimum version required by the contained command.
    /// Returns `nil` for non-command payloads and for compliant envelopes.
    /// Receivers MUST reject any envelope where this returns non-nil.
    public func commandVersionViolation() -> (claimed: Int, required: Int)? {
        guard case .command(let cmd) = payload else { return nil }
        let required = cmd.requiredProtocolVersion
        guard protocolVersion < required else { return nil }
        return (claimed: protocolVersion, required: required)
    }

    /// Computes the pairing transcript hash used in server-proof generation and
    /// verification. Binds the challenge nonce, device identity, Mac identity,
    /// and the negotiated protocol version into a single SHA-256 digest so that a
    /// replayed proof from a different session or a different peer is rejected.
    ///
    ///   transcript = nonce ‖ deviceID.uuid (16 bytes) ‖ macID.uuid (16 bytes)
    ///              ‖ UInt32(protocolVersion) big-endian (4 bytes)
    ///   result     = SHA-256(transcript)
    public static func pairingTranscriptHash(
        nonce: Data,
        deviceID: UUID,
        macID: UUID,
        protocolVersion: Int
    ) -> Data {
        var buf = nonce
        var devBytes = deviceID.uuid
        withUnsafeBytes(of: &devBytes) { buf.append(contentsOf: $0) }
        var macBytes = macID.uuid
        withUnsafeBytes(of: &macBytes) { buf.append(contentsOf: $0) }
        var ver = UInt32(protocolVersion).bigEndian
        withUnsafeBytes(of: &ver) { buf.append(contentsOf: $0) }
        return Data(SHA256.hash(data: buf))
    }

    public enum Payload: Codable, Sendable {
        case command(RemoteCommand)
        case volumeState(VolumeState)
        case ack(CommandAck)
        case error(RemoteError)
        /// Mac→iOS: delivers the session token + server proof after accepting a pairing request.
        /// `serverProof` = HMAC-SHA256(rotatedSharedSecret, "server-proof" ‖ transcriptHash)
        /// where transcriptHash = SHA-256(nonce ‖ deviceID ‖ macID ‖ protocolVersion).
        /// iOS MUST verify this proof before committing the new secret to the Keychain.
        case paired(sessionToken: String, serverProof: Data)
        case diagnosticsReport(MacDiagnosticsReport)
        case runningApps([RunningApp])
        /// Mac→iOS: sent immediately after a peer connects; iOS stores the MAC for Wake-on-LAN.
        case macInfo(MacInfoPayload)
        /// Mac→iOS: sent when an unknown device connects. iOS must respond with pinSubmit.
        case pinChallenge(nonce: Data, macID: UUID)
        /// iOS→Mac: device presents its identity + PIN (pin may be "" for trusted devices).
        /// response is HMAC-SHA256(sharedSecret, nonce) for trusted devices; Data() for new devices.
        case pinSubmit(pin: String, deviceID: UUID, deviceName: String, response: Data)
        /// Mac→iOS: PIN accepted or device already trusted. Mac then sends .paired immediately after.
        /// deviceSecret is a 256-bit shared secret stored in both Keychains for future HMAC auth.
        case pinAccepted(deviceSecret: Data)
        /// Mac→iOS: wrong PIN.
        case pinRejected(attemptsRemaining: Int)
        /// Mac→iOS: 3 failures, PIN invalidated. User must reset from Mac menu bar.
        case pinLocked
        /// Mac→iOS: stored secrets are out of sync. iOS must drop its secret and re-pair with PIN.
        case pinResyncRequired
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
    case mediaRewindTen
    case mediaForwardTen
    case ping
    case diagnosticsGet
    case keyCode(code: Int, modifiers: Int)
    case runningAppsGet
    case appActivate(bundleID: String)
    case appQuit(bundleID: String)
    case appLaunch(app: AppTarget)
    case cursorMove(dx: Float, dy: Float)
    case cursorLeftClick
    case cursorRightClick
    case cursorScroll(dy: Float)
    case typeText(text: String)
    case wakeDisplay

    /// Minimum protocol version a peer must support to handle this command.
    /// Senders use this to stamp the envelope; receivers reject envelopes above their currentVersion.
    public var requiredProtocolVersion: Int {
        switch self {
        case .diagnosticsGet: return 2
        case .keyCode, .runningAppsGet, .appActivate, .appQuit: return 3
        case .appLaunch: return 4
        case .cursorMove, .cursorLeftClick, .cursorRightClick, .cursorScroll, .typeText: return 5
        case .mediaRewindTen, .mediaForwardTen: return 6
        case .wakeDisplay: return 7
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

public struct MacInfoPayload: Codable, Sendable {
    public let wifiMACAddress: String?
    public let macID: UUID

    public init(wifiMACAddress: String?, macID: UUID) {
        self.wifiMACAddress = wifiMACAddress
        self.macID = macID
    }
}
