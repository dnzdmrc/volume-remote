import AppIntents
import WidgetKit
import VolumeRemoteShared
import CoreFoundation
import os

private let wtLog = Logger(subsystem: "com.volumeremote.debug", category: "widgettap")

private func optimisticWrite(_ state: SharedState) {
    guard let url = SharedState.stateFileURL(),
          let data = try? JSONEncoder().encode(state) else { return }
    try? data.write(to: url, options: .atomic)
    WidgetCenter.shared.reloadAllTimelines()
}

private func currentState() -> SharedState {
    SharedState.read() ?? .disconnectedPlaceholder
}

// Write command to shared store AND post Darwin signal, but only when recently connected.
// Taps on a disconnected widget, or when SharedState is stale (>60s without an update),
// are ignored so commands from a killed-app state don't execute on the next reconnect.
private let kStateFreshnessCutoff: TimeInterval = 60

private func queue(_ command: RemoteCommand, darwinName: String) {
    let s = currentState()
    let fresh = Date().timeIntervalSince(s.lastUpdated) < kStateFreshnessCutoff
    wtLog.log("tap \(darwinName, privacy: .public): conn=\(s.connectionState.rawValue, privacy: .public) age=\(Date().timeIntervalSince(s.lastUpdated))s")
    guard s.connectionState == .connected, fresh else {
        wtLog.error("tap \(darwinName, privacy: .public) DROPPED by freshness/connection guard")
        return
    }
    PendingCommandStore.append(command)
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        CFNotificationName("com.volumeremote.cmd.\(darwinName)" as CFString),
        nil, nil, true
    )
}

struct VolumeUpIntent: AppIntent {
    static var title: LocalizedStringResource = "Volume Up"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let s = currentState()
        let fresh = Date().timeIntervalSince(s.lastUpdated) < kStateFreshnessCutoff
        guard s.connectionState == .connected, fresh else { return .result() }
        let v = min(s.volume + 5, 100)
        optimisticWrite(SharedState(volume: v, muted: s.muted,
                                    connectionState: s.connectionState,
                                    isPlaying: s.isPlaying, deviceName: s.deviceName,
                                    lastUpdated: s.lastUpdated))
        queue(.volumeAdjust(delta: 5), darwinName: "volumeUp")
        return .result()
    }
}

struct VolumeDownIntent: AppIntent {
    static var title: LocalizedStringResource = "Volume Down"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let s = currentState()
        let fresh = Date().timeIntervalSince(s.lastUpdated) < kStateFreshnessCutoff
        guard s.connectionState == .connected, fresh else { return .result() }
        let v = max(s.volume - 5, 0)
        optimisticWrite(SharedState(volume: v, muted: s.muted,
                                    connectionState: s.connectionState,
                                    isPlaying: s.isPlaying, deviceName: s.deviceName,
                                    lastUpdated: s.lastUpdated))
        queue(.volumeAdjust(delta: -5), darwinName: "volumeDown")
        return .result()
    }
}

struct ToggleMuteIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Mute"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let s = currentState()
        let fresh = Date().timeIntervalSince(s.lastUpdated) < kStateFreshnessCutoff
        guard s.connectionState == .connected, fresh else { return .result() }
        optimisticWrite(SharedState(volume: s.volume, muted: !s.muted,
                                    connectionState: s.connectionState,
                                    isPlaying: s.isPlaying, deviceName: s.deviceName,
                                    lastUpdated: s.lastUpdated))
        queue(.volumeToggleMute, darwinName: "mute")
        return .result()
    }
}

struct MediaToggleIntent: AppIntent {
    static var title: LocalizedStringResource = "Play / Pause"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let s = currentState()
        let fresh = Date().timeIntervalSince(s.lastUpdated) < kStateFreshnessCutoff
        guard s.connectionState == .connected, fresh else { return .result() }
        optimisticWrite(SharedState(volume: s.volume, muted: s.muted,
                                    connectionState: s.connectionState,
                                    isPlaying: !s.isPlaying, deviceName: s.deviceName,
                                    lastUpdated: s.lastUpdated))
        queue(.mediaTogglePlayPause, darwinName: "play")
        return .result()
    }
}

struct MediaPrevIntent: AppIntent {
    static var title: LocalizedStringResource = "Previous / Rewind"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        queue(.mediaRewindTen, darwinName: "prev")
        return .result()
    }
}

struct MediaNextIntent: AppIntent {
    static var title: LocalizedStringResource = "Next / Skip"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        queue(.mediaForwardTen, darwinName: "next")
        return .result()
    }
}

struct MediaStopIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let s = currentState()
        let fresh = Date().timeIntervalSince(s.lastUpdated) < kStateFreshnessCutoff
        guard s.connectionState == .connected, fresh else { return .result() }
        optimisticWrite(SharedState(volume: s.volume, muted: s.muted,
                                    connectionState: s.connectionState,
                                    isPlaying: false, deviceName: s.deviceName,
                                    lastUpdated: s.lastUpdated))
        queue(.mediaPause, darwinName: "stop")
        return .result()
    }
}
