import VolumeRemoteShared

/// Serialises hold-loop volume commands so at most one volumeSet round-trip
/// is in-flight at a time; rapid enqueues coalesce to the latest value,
/// preventing out-of-order writes from racing concurrent tasks.
actor VolumeCommandQueue {
    private var pending: Int?
    private var flushing = false

    func enqueue(_ value: Int, via remote: any RemoteControlling) {
        pending = value
        guard !flushing else { return }
        flushing = true
        Task { await self.flush(via: remote) }
    }

    private func flush(via remote: any RemoteControlling) async {
        while let value = pending {
            pending = nil
            do {
                _ = try await remote.volumeSet(value)
            } catch {
                // Stop flushing on any transport/auth error — don't hammer a broken connection
                break
            }
        }
        flushing = false
    }
}
