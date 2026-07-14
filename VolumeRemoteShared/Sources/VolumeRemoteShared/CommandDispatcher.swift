import Foundation

/// Routes incoming RemoteCommands to the appropriate platform service and
/// produces wire-ready response payloads.
///
/// Isolation: @MainActor — all mutations to cachedIsPlaying happen on the
/// main actor, matching the AppState call site and avoiding data races.
///
/// Wire-behaviour invariants:
/// - cursorMove / cursorScroll return nil (fire-and-forget; caller must not
///   send a response envelope for these cases).
/// - appActivate / appQuit return .error when no matching app is running.
/// - All other thrown errors translate to .error(RemoteError(...)).
/// - cachedIsPlaying: volumeGet updates the cache from a fresh MediaRemote
///   query; volume set/adjust use the cached value to avoid the ~40ms
///   MediaRemote round-trip. Explicit media commands update the cache
///   optimistically without querying MediaRemote.
@MainActor
public final class CommandDispatcher {
    private let services: CommandServices

    // Cached playback state — querying MediaRemote on every volume mutation adds
    // ~40ms of private-framework latency to the hot path and can fire twice per
    // adjustVolume call. Instead: update the cache on volumeGet (connect + keepalive)
    // and on explicit media commands. Volume set/adjust use the cached value.
    private var cachedIsPlaying: Bool = false

    public init(services: CommandServices) {
        self.services = services
    }

    public func dispatch(_ cmd: RemoteCommand, commandId: UUID, connectedPeerCount: Int = 0) async -> RemoteEnvelope.Payload? {
        do {
            switch cmd {
            case .volumeGet:
                // Fresh query (connect / keepalive path) — update cache.
                let state = try await services.audio.getVolumeState()
                cachedIsPlaying = state.isPlaying
                return .volumeState(state)
            case .volumeSet(let value):
                // Hot path: CoreAudio + cached isPlaying, no MediaRemote query.
                return .volumeState(try await services.audio.setVolume(value, cachedIsPlaying: cachedIsPlaying))
            case .volumeAdjust(let delta):
                // Hot path: CoreAudio + cached isPlaying, no MediaRemote query.
                return .volumeState(try await services.audio.adjustVolume(delta: delta, cachedIsPlaying: cachedIsPlaying))
            case .volumeToggleMute:
                return .volumeState(try await services.audio.toggleMute())
            case .mediaPlay:
                try services.media.mediaPlay()
                cachedIsPlaying = true
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaPause:
                try services.media.mediaPause()
                cachedIsPlaying = false
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaTogglePlayPause:
                try services.media.mediaTogglePlayPause()
                cachedIsPlaying = !cachedIsPlaying
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaRewindTen:
                try services.media.mediaRewindTen()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaForwardTen:
                try services.media.mediaForwardTen()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .ping:
                return .ack(CommandAck(commandId: commandId, success: true))
            case .diagnosticsGet:
                return .diagnosticsReport(services.diagnostics.getDiagnosticsReport(connectedPeerCount: connectedPeerCount))
            case .keyCode(let code, let modifiers):
                try services.input.keyCode(code, modifiers: modifiers)
                return .ack(CommandAck(commandId: commandId, success: true))
            case .runningAppsGet:
                return .runningApps(services.apps.getRunningApps())
            case .appActivate(let bundleID):
                guard services.apps.appActivate(bundleID: bundleID) else {
                    return .error(RemoteError(commandId: commandId,
                                             message: "No running app with bundleID \(bundleID)"))
                }
                return .ack(CommandAck(commandId: commandId, success: true))
            case .appQuit(let bundleID):
                guard services.apps.appQuit(bundleID: bundleID) else {
                    return .error(RemoteError(commandId: commandId,
                                             message: "No running app with bundleID \(bundleID)"))
                }
                return .ack(CommandAck(commandId: commandId, success: true))
            case .appLaunch(let app):
                try services.apps.appLaunch(app)
                return .ack(CommandAck(commandId: commandId, success: true))
            case .cursorMove(let dx, let dy):
                try services.input.cursorMove(dx: Double(dx), dy: Double(dy))
                return nil
            case .cursorLeftClick:
                try services.input.cursorLeftClick()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .cursorRightClick:
                try services.input.cursorRightClick()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .cursorScroll(let dy):
                try services.input.cursorScroll(dy: Double(dy))
                return nil
            case .typeText(let text):
                try services.input.typeText(text)
                return .ack(CommandAck(commandId: commandId, success: true))
            case .wakeDisplay:
                services.display.wakeDisplay()
                return .ack(CommandAck(commandId: commandId, success: true))
            }
        } catch {
            return .error(RemoteError(commandId: commandId, message: error.localizedDescription))
        }
    }
}
