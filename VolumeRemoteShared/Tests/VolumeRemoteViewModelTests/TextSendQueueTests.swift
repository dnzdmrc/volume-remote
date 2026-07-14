import Foundation
import Testing
@testable import VolumeRemoteViewModel

private actor Barrier {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var opened = false
    func open() { opened = true; waiters.forEach { $0.resume() }; waiters.removeAll() }
    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

@Suite struct TextSendQueueTests {

    @Test @MainActor func fifoOrder() async throws {
        var order: [Int] = []
        let gate1 = Barrier()
        let gate2 = Barrier()
        let queue = TextSendQueue()

        queue.enqueue {
            await gate1.wait()
            order.append(1)
        }
        queue.enqueue {
            await gate2.wait()
            order.append(2)
        }

        await gate1.open()
        await gate2.open()
        // Yield until both items have run
        var spins = 0
        while order.count < 2, spins < 200 {
            try await Task.sleep(nanoseconds: 5_000_000)
            spins += 1
        }
        #expect(order == [1, 2], "queue must dispatch in FIFO order")
    }

    @Test @MainActor func clearDropsPendingItems() async throws {
        var ran: [Int] = []
        let firstStarted = Barrier()
        let releaseFirst = Barrier()
        let queue = TextSendQueue()

        // Item 1: slow — we use it to hold the flush while we clear
        queue.enqueue {
            await firstStarted.open()
            await releaseFirst.wait()
            ran.append(1)
        }
        // Item 2: queued but not yet dispatched when clear() is called
        queue.enqueue { ran.append(2) }

        // Wait until item 1 has started executing
        await firstStarted.wait()

        // Clear — item 2 must be dropped; item 1 is already in flight
        await MainActor.run { queue.clear() }

        // Release item 1 to complete
        await releaseFirst.open()

        // Give the queue time to drain
        try await Task.sleep(nanoseconds: 20_000_000)

        #expect(ran == [1], "in-flight item 1 must complete; queued item 2 must be dropped after clear()")
    }

    @Test @MainActor func enqueueAfterClearWorks() async throws {
        var ran: [Int] = []
        let queue = TextSendQueue()
        queue.enqueue { ran.append(1) }
        try await Task.sleep(nanoseconds: 10_000_000)
        queue.clear()
        queue.enqueue { ran.append(2) }
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(ran.contains(2), "enqueue after clear must work normally")
    }
}
