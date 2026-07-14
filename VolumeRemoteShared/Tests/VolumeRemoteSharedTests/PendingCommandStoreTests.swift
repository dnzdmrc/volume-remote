import Foundation
import Testing
@testable import VolumeRemoteShared

// All tests share static state on PendingCommandStore so the suite is serialized
// to prevent races between tests.
@Suite(.serialized) struct PendingCommandStoreTests {

    // Each test runs init() which redirects IO to a unique temp directory.
    // The directory is intentionally NOT cleaned up in deinit — it resides
    // in the OS temp dir and will be removed at reboot; keeping it avoids
    // a race if a background lock-file close races the rmdir.
    private let testDir: URL

    init() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PendingCommandStoreTests-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        testDir = dir
        PendingCommandStore.containerURLOverride = dir
        PendingCommandStore.onError = nil
        PendingCommandStore.nowOverride = nil
    }

    @Test func roundTrip() {
        PendingCommandStore.append(.volumeSet(value: 42))
        let drained = PendingCommandStore.drain()
        #expect(drained.count == 1)
        if case .volumeSet(value: 42) = drained[0] { } else {
            #expect(Bool(false), "expected volumeSet(42)")
        }
    }

    @Test func capDropsOldestEntries() {
        // Append maxEntries + 6 items; first 6 should be evicted
        for i in 0 ..< PendingCommandStore.maxEntries + 6 {
            PendingCommandStore.append(.volumeSet(value: i))
        }
        let drained = PendingCommandStore.drain()
        #expect(drained.count == PendingCommandStore.maxEntries)
        // First surviving entry must be volumeSet(6)
        if case .volumeSet(value: 6) = drained[0] { } else {
            #expect(Bool(false), "first 6 entries must be dropped; expected volumeSet(6), got \(drained[0])")
        }
    }

    @Test func corruptJsonCallsOnErrorAndReturnsEmpty() throws {
        // Write corrupt data directly to the file
        let url = testDir.appendingPathComponent("PendingCommands.json")
        try "not json }{".data(using: .utf8)!.write(to: url)

        var errors: [String] = []
        PendingCommandStore.onError = { errors.append($0) }

        let drained = PendingCommandStore.drain()
        #expect(drained.isEmpty, "corrupt store must drain to empty")
        #expect(!errors.isEmpty, "corrupt decode must call onError")
    }

    @Test func expiryFiltersOldEntries() {
        PendingCommandStore.append(.volumeSet(value: 99))
        // Simulate 61 seconds in the future — past the 60s expiry window
        PendingCommandStore.nowOverride = Date().addingTimeInterval(61)
        let drained = PendingCommandStore.drain()
        #expect(drained.isEmpty, "entries older than 60s must be filtered")
    }

    @Test func freshEntriesPassExpiry() {
        PendingCommandStore.append(.volumeSet(value: 77))
        let drained = PendingCommandStore.drain()
        #expect(drained.count == 1, "fresh entry must survive expiry filter")
    }

    @Test func drainEmptiesStore() {
        PendingCommandStore.append(.volumeSet(value: 1))
        _ = PendingCommandStore.drain()
        let second = PendingCommandStore.drain()
        #expect(second.isEmpty, "second drain must be empty")
    }
}
