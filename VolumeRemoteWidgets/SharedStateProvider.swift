import WidgetKit
import VolumeRemoteShared
import os

let wpLog = Logger(subsystem: "com.volumeremote.debug", category: "widgetread")

struct VolumeEntry: TimelineEntry {
    let date: Date
    let volume: Int
    let muted: Bool
    let connectionState: SharedState.ConnectionState
    let isPlaying: Bool
    let deviceName: String
    let cuteMode: Bool
    let cutePaletteRaw: String

    var theme: WidgetTheme {
        cuteMode ? .cute(palette: cutePaletteRaw) : .normal
    }

    static var placeholder: VolumeEntry {
        VolumeEntry(date: Date(), volume: 60, muted: false,
                    connectionState: .connected, isPlaying: false,
                    deviceName: "MacBook Pro", cuteMode: false, cutePaletteRaw: "peony")
    }

    static var disconnected: VolumeEntry {
        VolumeEntry(date: Date(), volume: 0, muted: false,
                    connectionState: .disconnected, isPlaying: false,
                    deviceName: "Mac", cuteMode: false, cutePaletteRaw: "peony")
    }

    init(from state: SharedState, cuteMode: Bool = false, cutePaletteRaw: String = "peony") {
        self.date = state.lastUpdated
        self.volume = state.volume
        self.muted = state.muted
        self.connectionState = state.connectionState
        self.isPlaying = state.isPlaying
        self.deviceName = state.deviceName
        self.cuteMode = cuteMode
        self.cutePaletteRaw = cutePaletteRaw
    }

    init(date: Date, volume: Int, muted: Bool,
         connectionState: SharedState.ConnectionState,
         isPlaying: Bool, deviceName: String,
         cuteMode: Bool = false, cutePaletteRaw: String = "peony") {
        self.date = date
        self.volume = volume
        self.muted = muted
        self.connectionState = connectionState
        self.isPlaying = isPlaying
        self.deviceName = deviceName
        self.cuteMode = cuteMode
        self.cutePaletteRaw = cutePaletteRaw
    }
}

struct VolumeStateProvider: TimelineProvider {
    private static let appGroup = "group.com.volumeremote.shared"

    private func readCutePrefs() -> (cuteMode: Bool, palette: String) {
        let ud = UserDefaults(suiteName: Self.appGroup)
        let cute    = ud?.bool(forKey: "cuteMode") ?? false
        let palette = ud?.string(forKey: "cute.palette") ?? "peony"
        return (cute, palette)
    }

    func placeholder(in context: Context) -> VolumeEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (VolumeEntry) -> Void) {
        let prefs = readCutePrefs()
        let entry = SharedState.read()
            .map { VolumeEntry(from: $0, cuteMode: prefs.cuteMode, cutePaletteRaw: prefs.palette) }
            ?? .disconnected
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VolumeEntry>) -> Void) {
        if let url = SharedState.stateFileURL() {
            let exists = FileManager.default.fileExists(atPath: url.path)
            if let s = SharedState.read() {
                wpLog.log("read OK conn=\(s.connectionState.rawValue, privacy: .public) vol=\(s.volume) age=\(Date().timeIntervalSince(s.lastUpdated))s path=\(url.path, privacy: .public)")
            } else {
                wpLog.error("read NIL (fileExists=\(exists)) path=\(url.path, privacy: .public)")
            }
        } else {
            wpLog.error("containerURL is NIL in widget extension — app group unavailable")
        }
        let prefs = readCutePrefs()
        let entry = SharedState.read()
            .map { state -> VolumeEntry in
                let stale = Date().timeIntervalSince(state.lastUpdated) > 60
                var e = VolumeEntry(from: state, cuteMode: prefs.cuteMode, cutePaletteRaw: prefs.palette)
                if stale && e.connectionState == .connected {
                    e = VolumeEntry(date: e.date, volume: e.volume, muted: e.muted,
                                    connectionState: .disconnected, isPlaying: e.isPlaying,
                                    deviceName: e.deviceName, cuteMode: e.cuteMode,
                                    cutePaletteRaw: e.cutePaletteRaw)
                }
                return e
            }
            ?? .disconnected
        // Refresh every 15 minutes as fallback; main app calls reloadAllTimelines on state changes
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
        var entries = [entry]
        if let state = SharedState.read(),
           entry.connectionState == .connected,
           Date().timeIntervalSince(state.lastUpdated) > 30 {
            let staleDate = state.lastUpdated.addingTimeInterval(60)
            var staleEntry = entry
            staleEntry = VolumeEntry(date: staleDate, volume: entry.volume, muted: entry.muted,
                                     connectionState: .disconnected, isPlaying: entry.isPlaying,
                                     deviceName: entry.deviceName, cuteMode: entry.cuteMode,
                                     cutePaletteRaw: entry.cutePaletteRaw)
            entries.append(staleEntry)
        }
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }
}
