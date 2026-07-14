import Foundation

// MARK: - Service protocols
//
// Platform-free contracts. Mac adapters live in the Mac target; fake
// implementations live in the shared test target for dispatcher testing.

/// Read/write access to the system audio output: volume, mute, and playback state.
/// The two `cachedIsPlaying` overloads avoid the ~40ms MediaRemote round-trip on
/// the hot volume-set / volume-adjust path.
public protocol AudioControlling {
    /// Full query including a MediaRemote isPlaying round-trip. Use on connect/keepalive.
    func getVolumeState() async throws -> VolumeState
    /// Hot-path set: CoreAudio write + caller-supplied isPlaying, no MediaRemote query.
    func setVolume(_ value: Int, cachedIsPlaying: Bool) async throws -> VolumeState
    /// Hot-path adjust: read-then-write + caller-supplied isPlaying.
    func adjustVolume(delta: Int, cachedIsPlaying: Bool) async throws -> VolumeState
    func toggleMute() async throws -> VolumeState
}

/// Transport commands via MediaRemote.framework (play/pause/toggle) and CGEvent (rewind/forward).
public protocol MediaControlling {
    func mediaPlay() throws
    func mediaPause() throws
    func mediaTogglePlayPause() throws
    /// Posts a CGEvent left-arrow key — skips ~10 s backward in most media apps.
    func mediaRewindTen() throws
    func mediaForwardTen() throws
}

/// Synthetic pointer/keyboard input via CGEvent.
public protocol InputInjecting {
    func cursorMove(dx: Double, dy: Double) throws
    func cursorLeftClick() throws
    func cursorRightClick() throws
    func cursorScroll(dy: Double) throws
    func typeText(_ text: String) throws
    func keyCode(_ code: Int, modifiers: Int) throws
}

/// NSWorkspace app listing and lifecycle management.
public protocol ApplicationManaging {
    func getRunningApps() -> [RunningApp]
    func appLaunch(_ app: AppTarget) throws
    /// Returns `false` when no running app matches `bundleID`.
    func appActivate(bundleID: String) -> Bool
    /// Returns `false` when no running app matches `bundleID`.
    func appQuit(bundleID: String) -> Bool
}

/// Diagnostics snapshot from ProcessInfo, Mach task API, and proc_pid_rusage.
public protocol DiagnosticsCollecting {
    func getDiagnosticsReport(connectedPeerCount: Int) -> MacDiagnosticsReport
}

/// Wi-Fi interface MAC address via SystemConfiguration + getifaddrs.
public protocol NetworkIdentityProviding {
    func getWiFiMACAddress() -> String?
}

/// Wakes the display via IOPMAssertionDeclareUserActivity.
public protocol DisplayWaking {
    func wakeDisplay()
}

// MARK: - Bundle

/// All seven platform services bundled for injection into CommandDispatcher.
public struct CommandServices {
    public let audio: any AudioControlling
    public let media: any MediaControlling
    public let input: any InputInjecting
    public let apps: any ApplicationManaging
    public let diagnostics: any DiagnosticsCollecting
    public let network: any NetworkIdentityProviding
    public let display: any DisplayWaking

    public init(
        audio: any AudioControlling,
        media: any MediaControlling,
        input: any InputInjecting,
        apps: any ApplicationManaging,
        diagnostics: any DiagnosticsCollecting,
        network: any NetworkIdentityProviding,
        display: any DisplayWaking
    ) {
        self.audio = audio
        self.media = media
        self.input = input
        self.apps = apps
        self.diagnostics = diagnostics
        self.network = network
        self.display = display
    }
}
