import Foundation
import VolumeRemoteShared
import VolumeRemoteViewModel

@MainActor
final class MockRemoteController: RemoteControlling {

    private var state = VolumeState(volume: 56, muted: false)

    func volumeGet() async throws -> VolumeState { state }

    func volumeSet(_ value: Int) async throws -> VolumeState {
        state = VolumeState(volume: max(0, min(100, value)), muted: state.muted)
        return state
    }

    func volumeAdjust(delta: Int) async throws -> VolumeState {
        state = VolumeState(volume: max(0, min(100, state.volume + delta)), muted: state.muted)
        return state
    }

    func volumeToggleMute() async throws -> VolumeState {
        state = VolumeState(volume: state.volume, muted: !state.muted)
        return state
    }

    func mediaPlay() async throws {}
    func mediaPause() async throws {}
    func mediaTogglePlayPause() async throws {}
    func mediaRewindTen() async throws {}
    func mediaForwardTen() async throws {}
    func ping() async throws {}

    func diagnosticsGet() async throws -> MacDiagnosticsReport {
        MacDiagnosticsReport(
            macModel: "MockMac",
            macSystemVersion: "14.0",
            macAppMemoryMB: 42,
            macAppCPUPercent: 0.5,
            macPhysicalMemoryMB: 8192,
            macThermalState: .nominal,
            macProcessorCount: 8,
            macUptimeSeconds: 3600,
            macAppUptimeSeconds: 120,
            macConnectedPeerCount: 1,
            macCollectedAt: Date()
        )
    }

    func keyCode(_ code: Int, modifiers: Int) async throws {}

    func runningAppsGet() async throws -> [RunningApp] {
        return [
            RunningApp(bundleID: "com.apple.Safari",     name: "Safari",   isActive: true),
            RunningApp(bundleID: "com.apple.finder",     name: "Finder",   isActive: false),
            RunningApp(bundleID: "com.microsoft.VSCode", name: "VS Code",  isActive: false),
            RunningApp(bundleID: "com.apple.Mail",       name: "Mail",     isActive: false),
            RunningApp(bundleID: "com.apple.Notes",      name: "Notes",    isActive: false),
        ]
    }

    func appActivate(bundleID: String) async throws {}
    func appQuit(bundleID: String) async throws {}
    func appLaunch(_ app: AppTarget) async throws {}
    func cursorMove(dx: Float, dy: Float) async throws {}
    func cursorLeftClick() async throws {}
    func cursorRightClick() async throws {}
    func cursorScroll(dy: Float) async throws {}
    func typeText(_ text: String) async throws {}
    func wakeDisplay() async throws {}
}
