import Foundation
import VolumeRemoteShared

@MainActor
protocol RemoteControlling: AnyObject, Sendable {
    func volumeGet() async throws -> VolumeState
    func volumeSet(_ value: Int) async throws -> VolumeState
    func volumeAdjust(delta: Int) async throws -> VolumeState
    func volumeToggleMute() async throws -> VolumeState
    func mediaPlay() async throws
    func mediaPause() async throws
    func mediaTogglePlayPause() async throws
    func ping() async throws
}
