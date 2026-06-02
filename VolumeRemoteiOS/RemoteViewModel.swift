import SwiftUI
import Combine
import VolumeRemoteShared

@MainActor
final class RemoteViewModel: ObservableObject {
    @Published var volume: Int
    @Published var muted: Bool
    @Published var isPlaying: Bool
    @Published var connectionOK: Bool = false
    @Published var lastError: String?

    var onReconnect: (() -> Void)?

    private var holdTask: Task<Void, Never>?
    private var setTask: Task<Void, Never>?
    private let remote: any RemoteControlling

    init(remote: any RemoteControlling) {
        self.remote = remote
        volume = 50
        muted = false
        isPlaying = false
        Task { await syncVolume() }
    }

    private func syncVolume() async {
        guard let state = try? await remote.volumeGet() else { return }
        guard volume != state.volume || muted != state.muted else { return }
        volume = state.volume
        muted  = state.muted
    }

    private func applyState(_ state: VolumeState) {
        guard volume != state.volume || muted != state.muted else { return }
        volume = state.volume
        muted  = state.muted
    }

    func volumeUp() {
        volume = min(100, volume + 2)
        Task { if let s = try? await remote.volumeAdjust(delta: 2) { applyState(s) } }
    }

    func volumeDown() {
        volume = max(0, volume - 2)
        Task { if let s = try? await remote.volumeAdjust(delta: -2) { applyState(s) } }
    }

    func toggleMute() {
        Task { if let s = try? await remote.volumeToggleMute() { applyState(s) } }
    }

    // Optimistic local update with concurrent ground-truth fetch.
    //
    // The hold starts with an immediate local increment and fires a volumeSet to the
    // Mac. Concurrently, it fetches the Mac's actual volume. After the 320ms ramp
    // delay, if the Mac came back with a value that diverges by more than 5 units
    // (e.g. the user also touched the Mac keyboard during the hold), we snap the
    // ring to ground truth before the fast loop continues. This keeps the ring
    // accurate without coupling every animation frame to a round-trip.
    func beginHoldVolume(up: Bool) {
        holdTask?.cancel()
        holdTask = Task {
            async let macBase: VolumeState? = try? await remote.volumeGet()

            let first = up ? min(100, volume + 2) : max(0, volume - 2)
            volume = first
            setTask?.cancel()
            setTask = Task { try? await remote.volumeSet(first) }

            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled else { return }

            if let base = await macBase, abs(base.volume - volume) > 5 {
                volume = up ? min(100, base.volume + 2) : max(0, base.volume - 2)
                muted  = base.muted
            }

            while !Task.isCancelled {
                let next = up ? min(100, volume + 2) : max(0, volume - 2)
                volume = next
                setTask?.cancel()
                setTask = Task { try? await remote.volumeSet(next) }
                try? await Task.sleep(nanoseconds: 55_000_000)
            }
        }
    }

    func endHoldVolume() {
        holdTask?.cancel()
        holdTask = nil
        setTask?.cancel()
        setTask = nil
        let final = volume
        Task { if let s = try? await remote.volumeSet(final) { applyState(s) } }
    }

    func mediaTogglePlayPause() {
        isPlaying.toggle()
        Task {
            do { try await remote.mediaTogglePlayPause() }
            catch { lastError = error.localizedDescription }
        }
    }

    func mediaPlay() {
        isPlaying = true
        Task {
            do { try await remote.mediaPlay() }
            catch { lastError = error.localizedDescription }
        }
    }

    func mediaPause() {
        isPlaying = false
        Task {
            do { try await remote.mediaPause() }
            catch { lastError = error.localizedDescription }
        }
    }
}
