import Foundation
import VolumeRemoteShared

public enum RemoteControllerError: Error, Sendable {
    case unexpectedResponse
    case serverError(String)
    case disconnected
    case cancelled
    case notPaired
    case timedOut
}

@MainActor
public protocol RemoteControlling: AnyObject, Sendable {
    func volumeGet() async throws -> VolumeState
    func volumeSet(_ value: Int) async throws -> VolumeState
    func volumeAdjust(delta: Int) async throws -> VolumeState
    func volumeToggleMute() async throws -> VolumeState
    func mediaPlay() async throws
    func mediaPause() async throws
    func mediaTogglePlayPause() async throws
    func mediaRewindTen() async throws
    func mediaForwardTen() async throws
    func ping() async throws
    func diagnosticsGet() async throws -> MacDiagnosticsReport
    func keyCode(_ code: Int, modifiers: Int) async throws
    func runningAppsGet() async throws -> [RunningApp]
    func appActivate(bundleID: String) async throws
    func appQuit(bundleID: String) async throws
    func appLaunch(_ app: AppTarget) async throws
    func cursorMove(dx: Float, dy: Float) async throws
    func cursorLeftClick() async throws
    func cursorRightClick() async throws
    func cursorScroll(dy: Float) async throws
    func typeText(_ text: String) async throws
    func wakeDisplay() async throws
}
