import Foundation
import Testing
@testable import VolumeRemoteShared

// MARK: - Spy implementations

private final class SpyAudio: AudioControlling {
    var result: VolumeState = VolumeState(volume: 50, muted: false, isPlaying: false)
    var shouldThrow: Error?
    var getVolumeCalled = false
    var setVolumeCalls: [(value: Int, cached: Bool)] = []
    var adjustVolumeCalls: [(delta: Int, cached: Bool)] = []
    var toggleMuteCalled = false

    func getVolumeState() async throws -> VolumeState {
        getVolumeCalled = true
        if let e = shouldThrow { throw e }
        return result
    }
    func setVolume(_ value: Int, cachedIsPlaying: Bool) async throws -> VolumeState {
        setVolumeCalls.append((value, cachedIsPlaying))
        if let e = shouldThrow { throw e }
        return result
    }
    func adjustVolume(delta: Int, cachedIsPlaying: Bool) async throws -> VolumeState {
        adjustVolumeCalls.append((delta, cachedIsPlaying))
        if let e = shouldThrow { throw e }
        return result
    }
    func toggleMute() async throws -> VolumeState {
        toggleMuteCalled = true
        if let e = shouldThrow { throw e }
        return result
    }
}

private final class SpyMedia: MediaControlling {
    var shouldThrow: Error?
    var playCalled = false
    var pauseCalled = false
    var toggleCalled = false
    var rewindCalled = false
    var forwardCalled = false

    func mediaPlay()             throws { playCalled   = true; if let e = shouldThrow { throw e } }
    func mediaPause()            throws { pauseCalled  = true; if let e = shouldThrow { throw e } }
    func mediaTogglePlayPause()  throws { toggleCalled = true; if let e = shouldThrow { throw e } }
    func mediaRewindTen()        throws { rewindCalled = true; if let e = shouldThrow { throw e } }
    func mediaForwardTen()       throws { forwardCalled = true; if let e = shouldThrow { throw e } }
}

private final class SpyInput: InputInjecting {
    var shouldThrow: Error?
    var moveCalls: [(dx: Double, dy: Double)] = []
    var leftClickCalled  = false
    var rightClickCalled = false
    var scrollCalls: [Double] = []
    var typeCalls: [String] = []
    var keyCodeCalls: [(code: Int, mods: Int)] = []

    func cursorMove(dx: Double, dy: Double) throws {
        moveCalls.append((dx, dy))
        if let e = shouldThrow { throw e }
    }
    func cursorLeftClick()  throws { leftClickCalled  = true; if let e = shouldThrow { throw e } }
    func cursorRightClick() throws { rightClickCalled = true; if let e = shouldThrow { throw e } }
    func cursorScroll(dy: Double) throws { scrollCalls.append(dy); if let e = shouldThrow { throw e } }
    func typeText(_ text: String) throws { typeCalls.append(text); if let e = shouldThrow { throw e } }
    func keyCode(_ code: Int, modifiers: Int) throws {
        keyCodeCalls.append((code, modifiers))
        if let e = shouldThrow { throw e }
    }
}

private final class SpyApps: ApplicationManaging {
    var shouldThrow: Error?
    var apps: [RunningApp] = []
    var activateReturns = true
    var quitReturns = true
    var activateCalls: [String] = []
    var quitCalls: [String] = []
    var launchCalls: [AppTarget] = []

    func getRunningApps() -> [RunningApp] { apps }
    func appLaunch(_ app: AppTarget) throws {
        launchCalls.append(app)
        if let e = shouldThrow { throw e }
    }
    func appActivate(bundleID: String) -> Bool {
        activateCalls.append(bundleID)
        return activateReturns
    }
    func appQuit(bundleID: String) -> Bool {
        quitCalls.append(bundleID)
        return quitReturns
    }
}

private final class SpyDiagnostics: DiagnosticsCollecting {
    var report: MacDiagnosticsReport = MacDiagnosticsReport(
        macModel: "TestMac",
        macSystemVersion: "14.0",
        macAppMemoryMB: 42,
        macAppCPUPercent: 1.5,
        macPhysicalMemoryMB: 8192,
        macThermalState: .nominal,
        macProcessorCount: 8,
        macUptimeSeconds: 3600,
        macAppUptimeSeconds: 120,
        macConnectedPeerCount: 0,
        macCollectedAt: Date(timeIntervalSince1970: 0)
    )
    var calledWithPeerCount: Int?

    func getDiagnosticsReport(connectedPeerCount: Int) -> MacDiagnosticsReport {
        calledWithPeerCount = connectedPeerCount
        return report
    }
}

private final class SpyNetwork: NetworkIdentityProviding {
    func getWiFiMACAddress() -> String? { nil }
}

private final class SpyDisplay: DisplayWaking {
    var wakeCalled = false
    func wakeDisplay() { wakeCalled = true }
}

// MARK: - Factory

@MainActor private func makeDispatcher(
    audio: SpyAudio = SpyAudio(),
    media: SpyMedia = SpyMedia(),
    input: SpyInput = SpyInput(),
    apps: SpyApps   = SpyApps(),
    diagnostics: SpyDiagnostics = SpyDiagnostics(),
    network: SpyNetwork = SpyNetwork(),
    display: SpyDisplay = SpyDisplay()
) -> CommandDispatcher {
    CommandDispatcher(services: CommandServices(
        audio: audio, media: media, input: input,
        apps: apps, diagnostics: diagnostics,
        network: network, display: display
    ))
}

private let fixedID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

// MARK: - Sentinel error for throw-path tests

private struct SentinelError: Error, LocalizedError {
    var errorDescription: String? { "sentinel" }
}

// MARK: - Tests

@MainActor
@Suite struct CommandDispatcherTests {

    // MARK: Volume

    @Test func volumeGet_callsAudioAndReturnsState() async {
        let audio = SpyAudio()
        audio.result = VolumeState(volume: 75, muted: false, isPlaying: true)
        let d = makeDispatcher(audio: audio)

        let payload = await d.dispatch(.volumeGet, commandId: fixedID)

        #expect(audio.getVolumeCalled)
        guard case .volumeState(let s) = payload else { Issue.record("expected volumeState"); return }
        #expect(s.volume == 75)
        #expect(s.isPlaying == true)
    }

    @Test func volumeGet_updatesCachedIsPlaying() async {
        let audio = SpyAudio()
        audio.result = VolumeState(volume: 50, muted: false, isPlaying: true)
        let d = makeDispatcher(audio: audio)

        _ = await d.dispatch(.volumeGet, commandId: fixedID)
        _ = await d.dispatch(.volumeSet(value: 30), commandId: fixedID)

        // setVolume should receive the cached isPlaying=true from volumeGet
        #expect(audio.setVolumeCalls.first?.cached == true)
    }

    @Test func volumeSet_usesCache_notFreshMediaRemote() async {
        let audio = SpyAudio()
        // volumeGet cache: isPlaying = false (default)
        let d = makeDispatcher(audio: audio)

        _ = await d.dispatch(.volumeSet(value: 42), commandId: fixedID)

        #expect(audio.setVolumeCalls.count == 1)
        #expect(audio.setVolumeCalls[0].value == 42)
        #expect(audio.setVolumeCalls[0].cached == false)   // cache starts false
        #expect(audio.getVolumeCalled == false)            // no fresh MediaRemote query
    }

    @Test func volumeAdjust_usesCache() async {
        let audio = SpyAudio()
        audio.result = VolumeState(volume: 50, muted: false, isPlaying: true)
        let d = makeDispatcher(audio: audio)

        _ = await d.dispatch(.volumeGet, commandId: fixedID)           // sets cache to true
        _ = await d.dispatch(.volumeAdjust(delta: -5), commandId: fixedID)

        #expect(audio.adjustVolumeCalls.first?.delta == -5)
        #expect(audio.adjustVolumeCalls.first?.cached == true)
    }

    @Test func volumeToggleMute_delegatesToAudio() async {
        let audio = SpyAudio()
        let d = makeDispatcher(audio: audio)

        let payload = await d.dispatch(.volumeToggleMute, commandId: fixedID)

        #expect(audio.toggleMuteCalled)
        guard case .volumeState = payload else { Issue.record("expected volumeState"); return }
    }

    @Test func volumeSet_returnsVolumeStatePayload() async {
        let audio = SpyAudio()
        audio.result = VolumeState(volume: 20, muted: true, isPlaying: false)
        let d = makeDispatcher(audio: audio)

        let payload = await d.dispatch(.volumeSet(value: 20), commandId: fixedID)

        guard case .volumeState(let s) = payload else { Issue.record("expected volumeState"); return }
        #expect(s.volume == 20)
        #expect(s.muted == true)
    }

    // MARK: Media

    @Test func mediaPlay_setsPlayingTrue_returnsAck() async {
        let media = SpyMedia()
        let audio = SpyAudio()
        // start with cached=false
        let d = makeDispatcher(audio: audio, media: media)

        let payload = await d.dispatch(.mediaPlay, commandId: fixedID)

        #expect(media.playCalled)
        guard case .ack(let a) = payload else { Issue.record("expected ack"); return }
        #expect(a.success)

        // verify cache updated: next volumeSet should pass true
        _ = await d.dispatch(.volumeSet(value: 10), commandId: fixedID)
        #expect(audio.setVolumeCalls.first?.cached == true)
    }

    @Test func mediaPause_setsPlayingFalse_returnsAck() async {
        let media = SpyMedia()
        let audio = SpyAudio()
        let d = makeDispatcher(audio: audio, media: media)

        // first set cache to true
        _ = await d.dispatch(.mediaPlay, commandId: fixedID)
        let payload = await d.dispatch(.mediaPause, commandId: fixedID)

        #expect(media.pauseCalled)
        guard case .ack(let a) = payload else { Issue.record("expected ack"); return }
        #expect(a.success)

        _ = await d.dispatch(.volumeSet(value: 10), commandId: fixedID)
        #expect(audio.setVolumeCalls.first?.cached == false)
    }

    @Test func mediaTogglePlayPause_flipsCache() async {
        let media = SpyMedia()
        let audio = SpyAudio()
        let d = makeDispatcher(audio: audio, media: media)

        // initial cache = false; toggle → true
        _ = await d.dispatch(.mediaTogglePlayPause, commandId: fixedID)
        _ = await d.dispatch(.volumeSet(value: 1), commandId: fixedID)
        #expect(audio.setVolumeCalls.last?.cached == true)

        // toggle again → false
        _ = await d.dispatch(.mediaTogglePlayPause, commandId: fixedID)
        _ = await d.dispatch(.volumeSet(value: 2), commandId: fixedID)
        #expect(audio.setVolumeCalls.last?.cached == false)
    }

    @Test func mediaTogglePlayPause_returnsAck() async {
        let d = makeDispatcher()
        let payload = await d.dispatch(.mediaTogglePlayPause, commandId: fixedID)
        guard case .ack(let a) = payload else { Issue.record("expected ack"); return }
        #expect(a.success)
    }

    @Test func mediaRewindTen_delegatesAndReturnsAck() async {
        let media = SpyMedia()
        let d = makeDispatcher(media: media)
        let payload = await d.dispatch(.mediaRewindTen, commandId: fixedID)
        #expect(media.rewindCalled)
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    @Test func mediaForwardTen_delegatesAndReturnsAck() async {
        let media = SpyMedia()
        let d = makeDispatcher(media: media)
        let payload = await d.dispatch(.mediaForwardTen, commandId: fixedID)
        #expect(media.forwardCalled)
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    // MARK: Input — cursor fire-and-forget

    @Test func cursorMove_returnsNil() async {
        let input = SpyInput()
        let d = makeDispatcher(input: input)
        let payload = await d.dispatch(.cursorMove(dx: 1.5, dy: -2.0), commandId: fixedID)
        #expect(payload == nil)
        #expect(input.moveCalls.count == 1)
        #expect(input.moveCalls[0].dx == 1.5)
        #expect(input.moveCalls[0].dy == -2.0)
    }

    @Test func cursorScroll_returnsNil() async {
        let input = SpyInput()
        let d = makeDispatcher(input: input)
        let payload = await d.dispatch(.cursorScroll(dy: -3.5), commandId: fixedID)
        #expect(payload == nil)
        #expect(input.scrollCalls.first == -3.5)
    }

    @Test func cursorLeftClick_returnsAck() async {
        let input = SpyInput()
        let d = makeDispatcher(input: input)
        let payload = await d.dispatch(.cursorLeftClick, commandId: fixedID)
        #expect(input.leftClickCalled)
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    @Test func cursorRightClick_returnsAck() async {
        let input = SpyInput()
        let d = makeDispatcher(input: input)
        let payload = await d.dispatch(.cursorRightClick, commandId: fixedID)
        #expect(input.rightClickCalled)
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    @Test func typeText_delegatesAndReturnsAck() async {
        let input = SpyInput()
        let d = makeDispatcher(input: input)
        let payload = await d.dispatch(.typeText(text: "hello"), commandId: fixedID)
        #expect(input.typeCalls.first == "hello")
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    @Test func keyCode_delegatesAndReturnsAck() async {
        let input = SpyInput()
        let d = makeDispatcher(input: input)
        let payload = await d.dispatch(.keyCode(code: 65, modifiers: 256), commandId: fixedID)
        #expect(input.keyCodeCalls.first?.code == 65)
        #expect(input.keyCodeCalls.first?.mods == 256)
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    // MARK: Apps

    @Test func runningAppsGet_returnsApps() async {
        let apps = SpyApps()
        apps.apps = [RunningApp(bundleID: "com.example.a", name: "App A", isActive: true)]
        let d = makeDispatcher(apps: apps)
        let payload = await d.dispatch(.runningAppsGet, commandId: fixedID)
        guard case .runningApps(let list) = payload else { Issue.record("expected runningApps"); return }
        #expect(list.count == 1)
        #expect(list[0].bundleID == "com.example.a")
    }

    @Test func appActivate_found_returnsAck() async {
        let apps = SpyApps()
        apps.activateReturns = true
        let d = makeDispatcher(apps: apps)
        let payload = await d.dispatch(.appActivate(bundleID: "com.example.b"), commandId: fixedID)
        #expect(apps.activateCalls.first == "com.example.b")
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    @Test func appActivate_notFound_returnsError() async {
        let apps = SpyApps()
        apps.activateReturns = false
        let d = makeDispatcher(apps: apps)
        let payload = await d.dispatch(.appActivate(bundleID: "com.missing"), commandId: fixedID)
        guard case .error(let e) = payload else { Issue.record("expected error"); return }
        #expect(e.message.contains("com.missing"))
        #expect(e.commandId == fixedID)
    }

    @Test func appQuit_found_returnsAck() async {
        let apps = SpyApps()
        apps.quitReturns = true
        let d = makeDispatcher(apps: apps)
        let payload = await d.dispatch(.appQuit(bundleID: "com.example.c"), commandId: fixedID)
        #expect(apps.quitCalls.first == "com.example.c")
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    @Test func appQuit_notFound_returnsError() async {
        let apps = SpyApps()
        apps.quitReturns = false
        let d = makeDispatcher(apps: apps)
        let payload = await d.dispatch(.appQuit(bundleID: "com.gone"), commandId: fixedID)
        guard case .error(let e) = payload else { Issue.record("expected error"); return }
        #expect(e.message.contains("com.gone"))
    }

    @Test func appLaunch_delegatesAndReturnsAck() async {
        let apps = SpyApps()
        let d = makeDispatcher(apps: apps)
        let payload = await d.dispatch(.appLaunch(app: .youtube), commandId: fixedID)
        #expect(apps.launchCalls.first == .youtube)
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    // MARK: Misc

    @Test func ping_returnsAck_noServiceCalled() async {
        let audio = SpyAudio()
        let media = SpyMedia()
        let d = makeDispatcher(audio: audio, media: media)

        let payload = await d.dispatch(.ping, commandId: fixedID)

        guard case .ack(let a) = payload else { Issue.record("expected ack"); return }
        #expect(a.success)
        #expect(a.commandId == fixedID)
        #expect(!audio.getVolumeCalled)
        #expect(!media.playCalled)
    }

    @Test func diagnosticsGet_passesPeerCount() async {
        let diag = SpyDiagnostics()
        let d = makeDispatcher(diagnostics: diag)
        let payload = await d.dispatch(.diagnosticsGet, commandId: fixedID, connectedPeerCount: 3)
        #expect(diag.calledWithPeerCount == 3)
        guard case .diagnosticsReport(let r) = payload else { Issue.record("expected diagnosticsReport"); return }
        #expect(r.macModel == "TestMac")
    }

    @Test func wakeDisplay_delegatesAndReturnsAck() async {
        let display = SpyDisplay()
        let d = makeDispatcher(display: display)
        let payload = await d.dispatch(.wakeDisplay, commandId: fixedID)
        #expect(display.wakeCalled)
        guard case .ack = payload else { Issue.record("expected ack"); return }
    }

    // MARK: Error translation

    @Test func audioThrow_translatestoErrorPayload() async {
        let audio = SpyAudio()
        audio.shouldThrow = SentinelError()
        let d = makeDispatcher(audio: audio)

        let payload = await d.dispatch(.volumeGet, commandId: fixedID)

        guard case .error(let e) = payload else { Issue.record("expected error"); return }
        #expect(e.message == "sentinel")
        #expect(e.commandId == fixedID)
    }

    @Test func mediaThrow_translatestoErrorPayload() async {
        let media = SpyMedia()
        media.shouldThrow = SentinelError()
        let d = makeDispatcher(media: media)

        let payload = await d.dispatch(.mediaPlay, commandId: fixedID)

        guard case .error(let e) = payload else { Issue.record("expected error"); return }
        #expect(e.message == "sentinel")
    }

    @Test func inputThrow_translatestoErrorPayload() async {
        let input = SpyInput()
        input.shouldThrow = SentinelError()
        let d = makeDispatcher(input: input)

        // cursorMove throws but should still yield error payload (not nil)
        let payload = await d.dispatch(.cursorLeftClick, commandId: fixedID)

        guard case .error(let e) = payload else { Issue.record("expected error"); return }
        #expect(e.message == "sentinel")
    }

    @Test func appLaunchThrow_translatestoErrorPayload() async {
        let apps = SpyApps()
        apps.shouldThrow = SentinelError()
        let d = makeDispatcher(apps: apps)

        let payload = await d.dispatch(.appLaunch(app: .netflix), commandId: fixedID)

        guard case .error(let e) = payload else { Issue.record("expected error"); return }
        #expect(e.message == "sentinel")
    }

    // MARK: cachedIsPlaying full sequence

    @Test func cacheSequence_volumeGet_play_toggle_pause() async {
        let audio = SpyAudio()
        audio.result = VolumeState(volume: 50, muted: false, isPlaying: false)
        let media = SpyMedia()
        let d = makeDispatcher(audio: audio, media: media)

        // volumeGet with isPlaying=false sets cache to false
        _ = await d.dispatch(.volumeGet, commandId: fixedID)
        _ = await d.dispatch(.volumeSet(value: 1), commandId: fixedID)
        #expect(audio.setVolumeCalls.last?.cached == false)

        // mediaPlay sets cache to true
        _ = await d.dispatch(.mediaPlay, commandId: fixedID)
        _ = await d.dispatch(.volumeSet(value: 2), commandId: fixedID)
        #expect(audio.setVolumeCalls.last?.cached == true)

        // mediaTogglePlayPause flips to false
        _ = await d.dispatch(.mediaTogglePlayPause, commandId: fixedID)
        _ = await d.dispatch(.volumeSet(value: 3), commandId: fixedID)
        #expect(audio.setVolumeCalls.last?.cached == false)

        // mediaPause confirms false (was already false, stays false)
        _ = await d.dispatch(.mediaPause, commandId: fixedID)
        _ = await d.dispatch(.volumeSet(value: 4), commandId: fixedID)
        #expect(audio.setVolumeCalls.last?.cached == false)
    }

    @Test func volumeGet_cacheFreshOverridesMediaCommandCache() async {
        let audio = SpyAudio()
        let d = makeDispatcher(audio: audio)

        // Set cache to true via mediaPlay
        _ = await d.dispatch(.mediaPlay, commandId: fixedID)

        // volumeGet returns isPlaying=false — should override the optimistic cache
        audio.result = VolumeState(volume: 50, muted: false, isPlaying: false)
        _ = await d.dispatch(.volumeGet, commandId: fixedID)

        _ = await d.dispatch(.volumeSet(value: 10), commandId: fixedID)
        #expect(audio.setVolumeCalls.last?.cached == false)
    }
}

// MARK: - Equatable conformance for optional payload comparison

extension RemoteEnvelope.Payload: Equatable {
    public static func == (lhs: RemoteEnvelope.Payload, rhs: RemoteEnvelope.Payload) -> Bool {
        switch (lhs, rhs) {
        case (.ack, .ack): return true
        case (.error, .error): return true
        case (.volumeState, .volumeState): return true
        case (.runningApps, .runningApps): return true
        case (.diagnosticsReport, .diagnosticsReport): return true
        default: return false
        }
    }
}
