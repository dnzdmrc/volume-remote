import VolumeRemoteShared

/// Coalescing volume-set queue: only the most-recently enqueued value is sent.
///
/// Drop-on-error policy: if `remote.volumeSet` throws, the in-flight value is
/// discarded and `pending` is cleared. Any value that arrived during the failed
/// await is also dropped. The next `enqueue` call starts a clean flush from
/// scratch — callers that need the value to arrive must re-enqueue it.
actor VolumeCommandQueue {
    private var pending: Int?
    private var flushing = false
    // Signalled when a flush drains to empty, used by finish(with:via:)
    // to wait for any in-flight send before sending the guaranteed-last value.
    private var flushDoneContinuation: CheckedContinuation<Void, Never>?

    func enqueue(_ value: Int, via remote: any VolumeControlling) {
        pending = value
        guard !flushing else { return }
        flushing = true
        Task { await self.flush(via: remote) }
    }

    /// Atomically replace any pending coalesced value and guarantee `value` is
    /// the last write to the Mac. Any value previously in `pending` (from an
    /// in-progress enqueue loop) is discarded; the currently in-flight
    /// volumeSet (if any) is allowed to complete, then `value` is sent as a
    /// single authoritative write. Throws if the final send fails.
    func finish(with value: Int, via remote: any VolumeControlling) async throws -> VolumeState {
        // Clear pending so the running flush exits after its current send.
        pending = nil
        if flushing {
            // Wait for the current flush to drain. The flush will see pending == nil
            // after its in-flight send completes and will call flushDoneContinuation.
            await withCheckedContinuation { cont in
                flushDoneContinuation = cont
            }
        }
        // Now not flushing. Send the final value directly under actor isolation so
        // no concurrent enqueue() can interleave.
        flushing = true
        defer { flushing = false }
        return try await remote.volumeSet(value)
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
        flushDoneContinuation?.resume()
        flushDoneContinuation = nil
    }
}
