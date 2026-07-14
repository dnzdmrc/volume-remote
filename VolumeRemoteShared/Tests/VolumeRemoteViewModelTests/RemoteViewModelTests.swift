import Foundation
import Testing
import VolumeRemoteShared
@testable import VolumeRemoteViewModel

// MARK: - Mock

@MainActor
final class MockRemote: RemoteControlling {
    var volumeGetResult: VolumeState = VolumeState(volume: 50, muted: false)
    var volumeSetResult: VolumeState = VolumeState(volume: 50, muted: false)
    var volumeAdjustResult: VolumeState = VolumeState(volume: 50, muted: false)

    var mediaPlayBehavior: (() async throws -> Void)?
    var mediaPauseBehavior: (() async throws -> Void)?
    var mediaToggleBehavior: (() async throws -> Void)?

    func volumeGet() async throws -> VolumeState { volumeGetResult }

    var volumeSetCallCount = 0
    var volumeSetBehavior: ((Int) async throws -> VolumeState)?

    func volumeSet(_ value: Int) async throws -> VolumeState {
        volumeSetCallCount += 1
        if let b = volumeSetBehavior { return try await b(value) }
        volumeSetResult = VolumeState(volume: value, muted: volumeSetResult.muted)
        return volumeSetResult
    }

    var volumeAdjustBehavior: ((Int) async throws -> VolumeState)?

    func volumeAdjust(delta: Int) async throws -> VolumeState {
        if let b = volumeAdjustBehavior { return try await b(delta) }
        let v = max(0, min(100, volumeAdjustResult.volume + delta))
        volumeAdjustResult = VolumeState(volume: v, muted: volumeAdjustResult.muted)
        return volumeAdjustResult
    }

    func volumeToggleMute() async throws -> VolumeState { volumeGetResult }

    func mediaPlay() async throws {
        if let b = mediaPlayBehavior { try await b() }
    }

    func mediaPause() async throws {
        if let b = mediaPauseBehavior { try await b() }
    }

    func mediaTogglePlayPause() async throws {
        if let b = mediaToggleBehavior { try await b() }
    }

    var mediaRewindTenCallCount = 0
    func mediaRewindTen() async throws { mediaRewindTenCallCount += 1 }

    var mediaForwardTenCallCount = 0
    func mediaForwardTen() async throws { mediaForwardTenCallCount += 1 }

    func ping() async throws {}

    func diagnosticsGet() async throws -> MacDiagnosticsReport {
        MacDiagnosticsReport(
            macModel: "TestMac", macSystemVersion: "14.0",
            macAppMemoryMB: 0, macAppCPUPercent: 0,
            macPhysicalMemoryMB: 8192, macThermalState: .nominal,
            macProcessorCount: 1, macUptimeSeconds: 0,
            macAppUptimeSeconds: 0, macConnectedPeerCount: 0,
            macCollectedAt: Date()
        )
    }

    func keyCode(_ code: Int, modifiers: Int) async throws {}
    func runningAppsGet() async throws -> [RunningApp] { [] }
    func appActivate(bundleID: String) async throws {}
    func appQuit(bundleID: String) async throws {}
    func appLaunch(_ app: AppTarget) async throws {}
    func cursorMove(dx: Float, dy: Float) async throws {}
    func cursorLeftClick() async throws {}
    func cursorRightClick() async throws {}
    func cursorScroll(dy: Float) async throws {}
    func typeText(_ text: String) async throws {}
    func wakeDisplay() async throws {}
}

// MARK: - Volume clamping

@Suite struct VolumeClampTests {
    @Test @MainActor func volumeUpClampsAt100() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.volume = 100
        vm.volumeUp()
        #expect(vm.volume == 100)
    }

    @Test @MainActor func volumeDownClampsAt0() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.volume = 0
        vm.volumeDown()
        #expect(vm.volume == 0)
    }

    @Test @MainActor func volumeUpIncrementsByTwo() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.volume = 50
        vm.volumeUp()
        #expect(vm.volume == 52)
    }

    @Test @MainActor func volumeDownDecrementsByTwo() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.volume = 50
        vm.volumeDown()
        #expect(vm.volume == 48)
    }
}

// MARK: - Error propagation (simulates timedOut / any remote failure)

private struct MockTransportError: Error, LocalizedError {
    var errorDescription: String? { "mock timeout" }
}

@Suite struct RemoteErrorHandlingTests {
    @Test @MainActor func mediaPlayRevertsIsPlayingOnError() async throws {
        let mock = MockRemote()
        mock.mediaPlayBehavior = { throw MockTransportError() }
        let vm = RemoteViewModel(remote: mock)
        vm.isPlaying = false
        vm.mediaPlay()
        // yield to let the Task spawned by mediaPlay() run
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.isPlaying == false)
        #expect(vm.lastError != nil)
    }

    @Test @MainActor func mediaPauseRevertsIsPlayingOnError() async throws {
        let mock = MockRemote()
        mock.mediaPauseBehavior = { throw MockTransportError() }
        let vm = RemoteViewModel(remote: mock)
        vm.isPlaying = true
        vm.mediaPause()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.isPlaying == true)
        #expect(vm.lastError != nil)
    }

    @Test @MainActor func mediaToggleSetsLastErrorOnFailure() async throws {
        let mock = MockRemote()
        mock.mediaToggleBehavior = { throw MockTransportError() }
        let vm = RemoteViewModel(remote: mock)
        let before = vm.isPlaying
        vm.mediaTogglePlayPause()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.isPlaying == before)
        #expect(vm.lastError != nil)
    }
}

// MARK: - Volume error revert

@Suite struct VolumeErrorRevertTests {
    @Test @MainActor func volumeUpRevertsOnError() async throws {
        let mock = MockRemote()
        mock.volumeAdjustBehavior = { _ in throw MockTransportError() }
        let vm = RemoteViewModel(remote: mock)
        vm.volume = 50
        vm.volumeUp()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 50, "optimistic increment must revert on error")
        #expect(vm.lastError != nil)
    }

    @Test @MainActor func volumeDownRevertsOnError() async throws {
        let mock = MockRemote()
        mock.volumeAdjustBehavior = { _ in throw MockTransportError() }
        let vm = RemoteViewModel(remote: mock)
        vm.volume = 50
        vm.volumeDown()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 50, "optimistic decrement must revert on error")
        #expect(vm.lastError != nil)
    }
}

// MARK: - Disconnect handling

@Suite struct DisconnectHandlingTests {
    @Test @MainActor func connectionOKCanBeCleared() {
        // Tests that connectionOK (the observable disconnect signal) can be
        // cleared from outside — this is what handleDisconnect() does in iOSAppState.
        let vm = RemoteViewModel(remote: MockRemote())
        vm.connectionOK = true
        vm.connectionOK = false
        #expect(vm.connectionOK == false)
    }

    @Test @MainActor func lastErrorClearsOnSubsequentSuccess() async throws {
        let mock = MockRemote()
        mock.mediaPlayBehavior = { throw MockTransportError() }
        let vm = RemoteViewModel(remote: mock)

        // Fail first — error must appear
        vm.mediaPlay()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.lastError != nil)

        // Succeed next — a successful media command clears lastError
        mock.mediaPlayBehavior = nil
        vm.mediaPlay()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.lastError == nil)
    }
}

// MARK: - App hint race

@Suite struct AppHintRaceTests {
    // Verifies that cancelling the first hint's expiry task does not clear a
    // newer hint. Without the guard-isCancelled fix, try? swallows CancellationError
    // and the nil-clear runs immediately, wiping the second hint.
    @Test @MainActor func laterHintSurvivesCancelledEarlierExpiry() async throws {
        let mock = MockRemote()
        let vm = RemoteViewModel(remote: mock)

        // Trigger first hint via launchApp (calls showAppHint internally)
        vm.launchApp(.youtube)
        try await Task.sleep(nanoseconds: 10_000_000) // let Task run; hint = "YouTube"

        // Second launch replaces hint and must cancel first hint's expiry task
        vm.launchApp(.netflix)
        try await Task.sleep(nanoseconds: 10_000_000) // let Task run; hint = "Netflix"

        // Without the fix: cancelled YouTube task runs appHintText = nil → hint is nil
        // With the fix: cancelled task checks isCancelled and returns → hint is "Netflix"
        #expect(vm.appHintText == "Netflix",
                "cancelled expiry task must not clear a newer hint")
    }
}

// MARK: - Stored MAC address cache

@Suite struct StoredMACAddressTests {
    @Test @MainActor func refreshInvokesResolverAndPublishesValue() {
        let vm = RemoteViewModel(remote: MockRemote())
        var resolverCalls = 0
        vm.resolveStoredMACAddress = {
            resolverCalls += 1
            return "aa:bb:cc:dd:ee:ff"
        }
        #expect(vm.storedMACAddress == nil)  // wiring the resolver alone must not resolve
        vm.refreshStoredMACAddress()
        #expect(resolverCalls == 1)
        #expect(vm.storedMACAddress == "aa:bb:cc:dd:ee:ff")
    }

    @Test @MainActor func readingCachedValueDoesNotInvokeResolver() {
        let vm = RemoteViewModel(remote: MockRemote())
        var resolverCalls = 0
        vm.resolveStoredMACAddress = {
            resolverCalls += 1
            return "aa:bb:cc:dd:ee:ff"
        }
        vm.refreshStoredMACAddress()
        _ = vm.storedMACAddress
        _ = vm.storedMACAddress
        #expect(resolverCalls == 1)
    }

    @Test @MainActor func refreshWithNilResolverYieldsNil() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.refreshStoredMACAddress()
        #expect(vm.storedMACAddress == nil)
    }

    @Test @MainActor func refreshClearsStaleValueWhenResolverReturnsNil() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.resolveStoredMACAddress = { "aa:bb:cc:dd:ee:ff" }
        vm.refreshStoredMACAddress()
        #expect(vm.storedMACAddress != nil)
        vm.resolveStoredMACAddress = { nil }
        vm.refreshStoredMACAddress()
        #expect(vm.storedMACAddress == nil)
    }
}

// MARK: - Hold-volume coalescing and cancellation
//
// beginHoldVolume puts the optimistic update inside a Task body (not synchronous),
// so tests must yield after calling it to let the Task body execute.

@Suite struct HoldVolumeTests {
    @MainActor private func makeVM(volume: Int) -> (RemoteViewModel, MockRemote) {
        let mock = MockRemote()
        mock.volumeGetResult = VolumeState(volume: volume, muted: false)
        let vm = RemoteViewModel(remote: mock)
        vm.volume = volume
        return (vm, mock)
    }

    @Test @MainActor func beginHoldUpMakesOptimisticIncrement() async throws {
        let (vm, _) = makeVM(volume: 50)
        vm.beginHoldVolume(up: true)
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 52)
    }

    @Test @MainActor func beginHoldDownMakesOptimisticDecrement() async throws {
        let (vm, _) = makeVM(volume: 50)
        vm.beginHoldVolume(up: false)
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 48)
    }

    @Test @MainActor func beginHoldUpClampsAt100() async throws {
        let (vm, _) = makeVM(volume: 99)
        vm.beginHoldVolume(up: true)
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 100)
        vm.beginHoldVolume(up: true)
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 100)
    }

    @Test @MainActor func beginHoldDownClampsAt0() async throws {
        let (vm, _) = makeVM(volume: 1)
        vm.beginHoldVolume(up: false)
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 0)
        vm.beginHoldVolume(up: false)
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 0)
    }

    @Test @MainActor func secondBeginCancelsPreviousAndAppliesNewDelta() async throws {
        let (vm, _) = makeVM(volume: 50)
        vm.beginHoldVolume(up: true)
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 52)
        vm.beginHoldVolume(up: false)  // cancels first hold, starts down hold from 52
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.volume == 50)  // max(0, 52 - 2)
    }

    @Test @MainActor func endHoldStopsRamp() async throws {
        let (vm, _) = makeVM(volume: 50)
        vm.beginHoldVolume(up: true)
        try await Task.sleep(nanoseconds: 10_000_000)
        let snapshot = vm.volume  // optimistic value after first tick
        vm.endHoldVolume()
        try await Task.sleep(nanoseconds: 200_000_000) // past the 55 ms ramp interval
        #expect(vm.volume == snapshot)
    }

    // Regression for the hold-at-bound spam: once the loop hits 100 it must not
    // keep calling volumeSet on every 55 ms tick.
    @Test @MainActor func holdAtUpperBoundDoesNotSpamVolumeSet() async throws {
        let mock = MockRemote()
        mock.volumeGetResult = VolumeState(volume: 100, muted: false)
        let vm = RemoteViewModel(remote: mock)
        vm.volume = 100
        vm.beginHoldVolume(up: true)
        // Wait past 320 ms ramp + two 55 ms while-loop ticks
        try await Task.sleep(nanoseconds: 430_000_000)
        // Only the single initial enqueue should have fired
        #expect(mock.volumeSetCallCount == 1)
        vm.endHoldVolume()
    }
}

// MARK: - mediaPrev / mediaNext / mediaStop passthroughs

@Suite struct MediaPassthroughTests {
    @Test @MainActor func mediaPrevCallsRewindTen() async throws {
        let mock = MockRemote()
        let vm = RemoteViewModel(remote: mock)
        vm.mediaPrev()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(mock.mediaRewindTenCallCount == 1)
    }

    @Test @MainActor func mediaNextCallsForwardTen() async throws {
        let mock = MockRemote()
        let vm = RemoteViewModel(remote: mock)
        vm.mediaNext()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(mock.mediaForwardTenCallCount == 1)
    }

    @Test @MainActor func mediaStopSetsIsPlayingFalse() async throws {
        let mock = MockRemote()
        let vm = RemoteViewModel(remote: mock)
        vm.isPlaying = true
        vm.mediaStop()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.isPlaying == false)
    }

    @Test @MainActor func mediaStopRevertsOnError() async throws {
        let mock = MockRemote()
        mock.mediaPauseBehavior = { throw MockTransportError() }
        let vm = RemoteViewModel(remote: mock)
        vm.isPlaying = true
        vm.mediaStop()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(vm.isPlaying == true)
        #expect(vm.lastError != nil)
    }
}

// MARK: - applyIfChanged includes isPlaying (regression for stale-isPlaying bug)

@Suite struct ApplyIfChangedTests {
    @Test @MainActor func updatesIsPlayingWhenOnlyIsPlayingChanged() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.volume = 50
        vm.muted = false
        vm.isPlaying = false
        vm.applyIfChanged(VolumeState(volume: 50, muted: false, isPlaying: true))
        #expect(vm.isPlaying == true)
    }

    @Test @MainActor func skipsUpdateWhenStateUnchanged() {
        let vm = RemoteViewModel(remote: MockRemote())
        vm.volume = 30
        vm.muted = true
        vm.isPlaying = true
        vm.applyIfChanged(VolumeState(volume: 30, muted: true, isPlaying: true))
        #expect(vm.volume == 30)
        #expect(vm.muted == true)
        #expect(vm.isPlaying == true)
    }
}

// MARK: - VolumeCommandQueue drop-on-error policy

// One-shot async gate for deterministic sequencing — no wall-clock sleeps,
// so the test cannot flake on a loaded CI runner.
private actor TestGate {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var opened = false

    func open() {
        opened = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }

    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

@Suite struct VolumeCommandQueueTests {
    // A value enqueued while the queue is mid-flush on a failing call must be
    // dropped; per the documented drop-on-error policy, callers re-enqueue and
    // the queue recovers cleanly.
    @Test @MainActor func dropOnErrorPolicyDiscardsEnqueuedDuringFlush() async throws {
        let mock = MockRemote()
        var sentValues: [Int] = []
        var callIndex = 0

        let firstCallRunning = TestGate()
        let failNow = TestGate()

        mock.volumeSetBehavior = { value in
            callIndex += 1
            if callIndex == 1 {
                // Deterministic failure window: signal the test we are
                // mid-flush, then hold until it releases us to throw.
                await firstCallRunning.open()
                await failNow.wait()
                throw MockTransportError()
            }
            sentValues.append(value)
            return VolumeState(volume: value, muted: false)
        }

        let queue = VolumeCommandQueue()

        await queue.enqueue(42, via: mock)
        await firstCallRunning.wait()
        // Guaranteed mid-flush: 99 lands in `pending` during the failing call
        // and must be discarded when the error clears it.
        await queue.enqueue(99, via: mock)
        await failNow.open()

        // Policy: dropped values must be re-enqueued by callers. Retry until
        // the queue accepts one — bounded, no fixed timing assumptions.
        var attempts = 0
        while !sentValues.contains(77), attempts < 200 {
            attempts += 1
            await queue.enqueue(77, via: mock)
            try await Task.sleep(nanoseconds: 10_000_000)
        }

        #expect(!sentValues.contains(99), "value enqueued during a failing flush must be dropped")
        #expect(sentValues.contains(77), "queue must recover and send values enqueued after the error")
    }

    // slow in-flight send + pending older value + release → final must win
    @Test @MainActor func finishWinsOverPendingCoalesced() async throws {
        let mock = MockRemote()
        var sentValues: [Int] = []

        let firstCallRunning = TestGate()
        let releaseFirst = TestGate()

        mock.volumeSetBehavior = { value in
            sentValues.append(value)
            if value == 42 {
                await firstCallRunning.open()
                await releaseFirst.wait()
            }
            return VolumeState(volume: value, muted: false)
        }

        let queue = VolumeCommandQueue()

        // Start a slow flush with 42
        await queue.enqueue(42, via: mock)
        await firstCallRunning.wait()

        // Enqueue an older-intermediate value while flush is mid-send
        await queue.enqueue(50, via: mock)

        // Finish must displace 50 and guarantee 99 is last
        let finishTask = Task { try await queue.finish(with: 99, via: mock) }

        // Release the in-flight send
        await releaseFirst.open()

        let state = try await finishTask.value
        #expect(state.volume == 99)
        #expect(sentValues.last == 99, "final value must be the last write")
        #expect(!sentValues.contains(50), "intermediate pending value must be discarded")
    }
}
