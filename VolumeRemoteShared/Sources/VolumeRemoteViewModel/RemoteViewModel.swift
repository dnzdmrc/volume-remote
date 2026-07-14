import Combine
import Foundation
import VolumeRemoteShared

@MainActor
public final class RemoteViewModel: ObservableObject {
    @Published public var volume: Int
    @Published public var muted: Bool
    @Published public var isPlaying: Bool
    @Published public var connectionOK: Bool = false
    @Published public var lastError: String?
    @Published public var appHintText: String? = nil
    @Published public var errorBanner: ErrorBanner?

    public var onReconnect: (() -> Void)?

    public var resolveStoredMACAddress: (() -> String?)? = nil
    // Cached — resolution hits the Keychain, far too slow to run on every
    // SwiftUI body evaluation. Refresh at the points where it can change.
    @Published public private(set) var storedMACAddress: String? = nil

    public func refreshStoredMACAddress() {
        storedMACAddress = resolveStoredMACAddress?()
    }

    private var holdTask: Task<Void, Never>?
    private var appHintTask: Task<Void, Never>?
    private let cmdQueue = VolumeCommandQueue()
    private let remote: any VolumeControlling & MediaControlling & SystemControlling

    public init(remote: any VolumeControlling & MediaControlling & SystemControlling) {
        self.remote = remote
        volume = 50
        muted = false
        isPlaying = false
        Task { await syncVolume() }
    }

    private func syncVolume() async {
        guard let state = try? await remote.volumeGet() else { return }
        applyState(state)
    }

    private func applyState(_ state: VolumeState) {
        volume    = state.volume
        muted     = state.muted
        isPlaying = state.isPlaying
    }

    // For callers that only need to sync state and want to skip the publish
    // if nothing changed (e.g. keepalive and probe loops).
    public func applyIfChanged(_ state: VolumeState) {
        guard volume != state.volume || muted != state.muted || isPlaying != state.isPlaying else { return }
        applyState(state)
    }

    public func volumeUp() {
        let previous = volume
        volume = min(100, volume + 2)
        Task {
            do { applyState(try await remote.volumeAdjust(delta: 2)) }
            catch { volume = previous; showError(error) }
        }
    }

    public func volumeDown() {
        let previous = volume
        volume = max(0, volume - 2)
        Task {
            do { applyState(try await remote.volumeAdjust(delta: -2)) }
            catch { volume = previous; showError(error) }
        }
    }

    public func toggleMute() {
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
    public func beginHoldVolume(up: Bool) {
        holdTask?.cancel()
        holdTask = Task {
            async let macBase: VolumeState? = try? await remote.volumeGet()

            let first = up ? min(100, volume + 2) : max(0, volume - 2)
            volume = first
            await cmdQueue.enqueue(first, via: remote)

            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled else { return }

            if let base = await macBase, abs(base.volume - volume) > 5 {
                volume = up ? min(100, base.volume + 2) : max(0, base.volume - 2)
                muted  = base.muted
            }

            while !Task.isCancelled {
                let next = up ? min(100, volume + 2) : max(0, volume - 2)
                if next != volume {
                    volume = next
                    await cmdQueue.enqueue(next, via: remote)
                }
                try? await Task.sleep(nanoseconds: 55_000_000)
            }
        }
    }

    public func endHoldVolume() {
        holdTask?.cancel()
        holdTask = nil
        let final = volume
        // Route through the queue so the final value is guaranteed to be the last
        // write — an older coalesced value from the just-cancelled hold loop cannot
        // land on the Mac after this send.
        Task {
            do {
                let s = try await cmdQueue.finish(with: final, via: remote)
                applyState(s)
            } catch {
                showError(error)
            }
        }
    }

    public func mediaTogglePlayPause() {
        let previous = isPlaying
        isPlaying.toggle()
        Task {
            do { try await remote.mediaTogglePlayPause(); lastError = nil }
            catch { isPlaying = previous; showError(error) }
        }
    }

    public func mediaPlay() {
        let previous = isPlaying
        isPlaying = true
        Task {
            do { try await remote.mediaPlay(); lastError = nil }
            catch { isPlaying = previous; showError(error) }
        }
    }

    public func mediaPause() {
        let previous = isPlaying
        isPlaying = false
        Task {
            do { try await remote.mediaPause(); lastError = nil }
            catch { isPlaying = previous; showError(error) }
        }
    }

    public func mediaStop() {
        let previous = isPlaying
        isPlaying = false
        Task {
            do { try await remote.mediaPause() }
            catch { isPlaying = previous; showError(error) }
        }
    }

    public func mediaPrev() {
        Task {
            do { try await remote.mediaRewindTen() }
            catch { showError(error) }
        }
    }

    public func mediaNext() {
        Task {
            do { try await remote.mediaForwardTen() }
            catch { showError(error) }
        }
    }

    public func wakeDisplay() {
        Task {
            do { try await remote.wakeDisplay() }
            catch { showError(error) }
        }
    }

    public func showError(_ error: Error) {
        guard let banner = mapToErrorBanner(error) else { return }
        errorBanner = banner
        lastError = banner.title
        if banner.severity == .transient {
            let id = banner.id
            Task {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if errorBanner?.id == id { errorBanner = nil }
            }
        }
    }

    public func launchApp(_ app: AppTarget) {
        Task {
            do {
                try await remote.appLaunch(app)
                showAppHint(app.displayName)
            } catch {
                showError(error)
            }
        }
    }

    private func showAppHint(_ name: String) {
        appHintTask?.cancel()
        appHintText = name
        appHintTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            // Guard cancellation: when this task is cancelled the sleep throws
            // CancellationError which try? silently swallows, and without this
            // guard the nil-clear would still run and wipe a newer hint.
            guard !Task.isCancelled else { return }
            appHintText = nil
        }
    }

}
