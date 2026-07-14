import WidgetKit
import VolumeRemoteShared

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

    func withConnectionState(_ state: SharedState.ConnectionState, at date: Date) -> VolumeEntry {
        VolumeEntry(date: date, volume: volume, muted: muted,
                    connectionState: state, isPlaying: isPlaying, deviceName: deviceName,
                    cuteMode: cuteMode, cutePaletteRaw: cutePaletteRaw)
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
        // Single read — consistent snapshot for the snapshot view.
        let entry = SharedState.read()
            .map { VolumeEntry(from: $0, cuteMode: prefs.cuteMode, cutePaletteRaw: prefs.palette) }
            ?? .disconnected
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VolumeEntry>) -> Void) {
        let prefs = readCutePrefs()
        // Single read — all timeline entries derive from the same snapshot so
        // there is no risk of inconsistent connection-state / volume between entries.
        let snapshot = SharedState.read()
        let (entries, policy) = Self.makeTimeline(snapshot: snapshot, prefs: prefs, now: Date())
        completion(Timeline(entries: entries, policy: policy))
    }

    // Extracted as a static pure function so the entry-derivation logic is
    // independently testable without a WidgetKit timeline context.
    static func makeTimeline(
        snapshot: SharedState?,
        prefs: (cuteMode: Bool, palette: String),
        now: Date
    ) -> ([VolumeEntry], TimelineReloadPolicy) {
        // Fallback refresh interval: 15 min. The main app calls reloadAllTimelines
        // on every state change so this is only a backstop.
        let fallbackRefresh = now.addingTimeInterval(900)

        guard let state = snapshot else {
            return ([.disconnected], .after(fallbackRefresh))
        }

        let staleDeadline = state.lastUpdated.addingTimeInterval(60)
        let entry = VolumeEntry(from: state, cuteMode: prefs.cuteMode, cutePaletteRaw: prefs.palette)

        // If already past the stale deadline and still showing connected,
        // flip to disconnected immediately — no future entry needed.
        if now >= staleDeadline && entry.connectionState == .connected {
            return ([entry.withConnectionState(.disconnected, at: entry.date)], .after(fallbackRefresh))
        }

        var entries = [entry]

        // When connected, always schedule a disconnected entry at staleDeadline
        // and set the policy deadline to match so WidgetKit delivers it on time
        // even if the main app never calls reloadAllTimelines.
        if entry.connectionState == .connected {
            entries.append(entry.withConnectionState(.disconnected, at: staleDeadline))
            return (entries, .after(staleDeadline))
        }

        return (entries, .after(fallbackRefresh))
    }
}
