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
                // Stop flushing on any transport/auth error — don't hammer a broken connection
                break
            }
        }
        flushing = false
    }
}
