import Foundation
import VolumeRemoteShared

@MainActor
final class CommandDispatcher {
    private let handler: CommandHandler

    // Cached playback state — querying MediaRemote on every volume mutation adds
    // ~40ms of private-framework latency to the hot path and can fire twice per
    // adjustVolume call. Instead: update the cache on volumeGet (connect + keepalive)
    // and on explicit media commands. Volume set/adjust use the cached value.
    private var cachedIsPlaying: Bool = false

    init(handler: CommandHandler) {
        self.handler = handler
    }

    func dispatch(_ cmd: RemoteCommand, commandId: UUID, connectedPeerCount: Int = 0) async -> RemoteEnvelope.Payload? {
        do {
            switch cmd {
            case .volumeGet:
                // Fresh query (connect / keepalive path) — update cache.
                let state = try await handler.getVolumeState()
                cachedIsPlaying = state.isPlaying
                return .volumeState(state)
            case .volumeSet(let value):
                // Hot path: CoreAudio + cached isPlaying, no MediaRemote query.
                return .volumeState(try await handler.setVolume(value, cachedIsPlaying: cachedIsPlaying))
            case .volumeAdjust(let delta):
                // Hot path: CoreAudio + cached isPlaying, no MediaRemote query.
                return .volumeState(try await handler.adjustVolume(delta: delta, cachedIsPlaying: cachedIsPlaying))
            case .volumeToggleMute:
                return .volumeState(try await handler.toggleMute())
            case .mediaPlay:
                try handler.mediaPlay()
                cachedIsPlaying = true
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaPause:
                try handler.mediaPause()
                cachedIsPlaying = false
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaTogglePlayPause:
                try handler.mediaTogglePlayPause()
                cachedIsPlaying = !cachedIsPlaying
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaRewindTen:
                try handler.mediaRewindTen()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .mediaForwardTen:
                try handler.mediaForwardTen()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .ping:
                return .ack(CommandAck(commandId: commandId, success: true))
            case .diagnosticsGet:
                return .diagnosticsReport(handler.getDiagnosticsReport(connectedPeerCount: connectedPeerCount))
            case .keyCode(let code, let modifiers):
                try handler.keyCode(code, modifiers: modifiers)
                return .ack(CommandAck(commandId: commandId, success: true))
            case .runningAppsGet:
                return .runningApps(handler.getRunningApps())
            case .appActivate(let bundleID):
                guard handler.appActivate(bundleID: bundleID) else {
                    return .error(RemoteError(commandId: commandId,
                                              message: "No running app with bundleID \(bundleID)"))
                }
                return .ack(CommandAck(commandId: commandId, success: true))
            case .appQuit(let bundleID):
                guard handler.appQuit(bundleID: bundleID) else {
                    return .error(RemoteError(commandId: commandId,
                                              message: "No running app with bundleID \(bundleID)"))
                }
                return .ack(CommandAck(commandId: commandId, success: true))
            case .appLaunch(let app):
                try handler.appLaunch(app)
                return .ack(CommandAck(commandId: commandId, success: true))
            case .cursorMove(let dx, let dy):
                try handler.cursorMove(dx: CGFloat(dx), dy: CGFloat(dy))
                return nil
            case .cursorLeftClick:
                try handler.cursorLeftClick()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .cursorRightClick:
                try handler.cursorRightClick()
                return .ack(CommandAck(commandId: commandId, success: true))
            case .cursorScroll(let dy):
                try handler.cursorScroll(dy: CGFloat(dy))
                return nil
            case .typeText(let text):
                try handler.typeText(text)
                return .ack(CommandAck(commandId: commandId, success: true))
            case .wakeDisplay:
                handler.wakeDisplay()
                return .ack(CommandAck(commandId: commandId, success: true))
            }
        } catch {
            return .error(RemoteError(commandId: commandId, message: error.localizedDescription))
        }
    }
}
