// Serial FIFO queue for text and key-code sends. All methods are @MainActor-
// isolated, matching the ViewModel that owns it.
//
// Design notes:
//  - Head-index buffer: `items.removeFirst()` is O(n). Instead, `headIndex`
//    advances through the array and memory is reclaimed in bulk every 64 items,
//    keeping the hot-path O(1).
//  - clear(): resets the queue instantly. Call on session change / disconnect so
//    keystrokes queued for the old session cannot bleed into a rapid reconnect.
//    Items already dispatched to `await work()` finish naturally (they are past
//    the head); only items still in the buffer are discarded.
@MainActor
public final class TextSendQueue {
    private var items: [() async -> Void] = []
    private var headIndex = 0
    private var flushing = false

    public init() {}

    public func enqueue(_ work: @escaping () async -> Void) {
        items.append(work)
        guard !flushing else { return }
        flushing = true
        Task { await self.flush() }
    }

    /// Drop all queued (not yet dispatched) items. The currently executing item
    /// (if any) runs to completion — cancellation of side-effectful network sends
    /// is not safe without a per-item token, and the in-flight item is close to done.
    public func clear() {
        items.removeAll()
        headIndex = 0
    }

    private func flush() async {
        while headIndex < items.count {
            let work = items[headIndex]
            headIndex += 1
            // Compact: once 64 items have been consumed, free the leading storage.
            if headIndex >= 64 {
                items.removeFirst(headIndex)
                headIndex = 0
            }
            await work()
        }
        items.removeAll()
        headIndex = 0
        flushing = false
    }
}
