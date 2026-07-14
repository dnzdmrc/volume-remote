/// Coalescing volume-set queue: only the most-recently enqueued value is sent.
///
/// Drop-on-error policy: if `remote.volumeSet` throws, the in-flight value is
/// discarded and `pending` is cleared. Any value that arrived during the failed
/// await is also dropped. The next `enqueue` call starts a clean flush from
/// scratch — callers that need the value to arrive must re-enqueue it.
actor VolumeCommandQueue {
    private var pending: Int?
    private var flushing = false

    func enqueue(_ value: Int, via remote: any VolumeControlling) {
        pending = value
        guard !flushing else { return }
        flushing = true
        Task { await self.flush(via: remote) }
    }

    private func flush(via remote: any VolumeControlling) async {
        while let value = pending {
            pending = nil
            do {
                _ = try await remote.volumeSet(value)
            } catch {
                // Stop flushing and drop any value that arrived during the failed
                // await — don't hammer a broken connection and don't leak stale state.
                pending = nil
                break
            }
        }
        flushing = false
    }
}
