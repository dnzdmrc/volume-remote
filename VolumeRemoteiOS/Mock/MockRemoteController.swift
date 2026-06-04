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
    func ping() async throws {}
}
