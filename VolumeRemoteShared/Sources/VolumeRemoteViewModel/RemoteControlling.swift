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

// The remote surface is split by concern so a consumer (or a test double)
// only needs the slice it actually drives. `RemoteController` conforms to
// the composed `RemoteControlling`; view models depend on the narrowest
// combination that covers their calls.

@MainActor
public protocol VolumeControlling: AnyObject, Sendable {
    func volumeGet() async throws -> VolumeState
    func volumeSet(_ value: Int) async throws -> VolumeState
    func volumeAdjust(delta: Int) async throws -> VolumeState
    func volumeToggleMute() async throws -> VolumeState
}

@MainActor
public protocol MediaControlling: AnyObject, Sendable {
    func mediaPlay() async throws
    func mediaPause() async throws
    func mediaTogglePlayPause() async throws
    func mediaRewindTen() async throws
    func mediaForwardTen() async throws
}

@MainActor
public protocol TrackpadControlling: AnyObject, Sendable {
    func cursorMove(dx: Float, dy: Float) async throws
    func cursorLeftClick() async throws
    func cursorRightClick() async throws
    func cursorScroll(dy: Float) async throws
    func typeText(_ text: String) async throws
}

@MainActor
public protocol SystemControlling: AnyObject, Sendable {
    func ping() async throws
    func diagnosticsGet() async throws -> MacDiagnosticsReport
    func keyCode(_ code: Int, modifiers: Int) async throws
    func runningAppsGet() async throws -> [RunningApp]
    func appActivate(bundleID: String) async throws
    func appQuit(bundleID: String) async throws
    func appLaunch(_ app: AppTarget) async throws
    func wakeDisplay() async throws
}

public typealias RemoteControlling = VolumeControlling & MediaControlling & TrackpadControlling & SystemControlling
