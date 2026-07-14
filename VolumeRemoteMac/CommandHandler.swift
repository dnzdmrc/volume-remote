// CommandHandler.swift — Mac-target OS adapters
//
// Splits the former god-object CommandHandler into seven concrete types, each
// implementing one platform-free protocol from VolumeRemoteShared:
//
//   CoreAudioController   — AudioControlling
//   MediaRemoteController — MediaControlling
//   CGEventInjector       — InputInjecting
//   WorkspaceApplicationManager — ApplicationManaging
//   SystemDiagnostics     — DiagnosticsCollecting
//   WiFiIdentity          — NetworkIdentityProviding
//   DisplayWaker          — DisplayWaking
//
// All types are plain structs except SystemDiagnostics (which keeps mutable
// delta-CPU state). Private helpers shared across types are file-private
// top-level functions.

import Foundation
import CoreAudio
import Darwin
import AppKit
import IOKit.pwr_mgt
import SystemConfiguration
import VolumeRemoteShared

// MARK: - File-private globals

private let kHIDTap = CGEventTapLocation(rawValue: 0)!

private let appLaunchTime = Date()

// Tracks the last proc_pid_rusage sample for CPU-delta calculation.
// Updated on each call to getDiagnosticsReport so successive calls yield a
// meaningful % rather than a lifetime average. First call returns 0.0.
private struct CPUSample {
    let cpuNs: UInt64   // cumulative user + system time in nanoseconds
    let wallNs: UInt64  // monotonic wall time in nanoseconds (mach_absolute_time-based)
}
private var lastCPUSample: CPUSample?

// MARK: - MRMediaRemote private framework bridge
//
// MediaRemote.framework is a private Apple framework that exposes system-wide
// now-playing control and state — the same surface used by Control Centre and
// the Touch Bar. We load it at runtime via dlopen rather than linking at build
// time so the binary doesn't carry a hard dependency on a private symbol, which
// would cause immediate App Store rejection. The two functions we use:
//
//   MRMediaRemoteSendCommand(UInt32, AnyObject?)
//     Sends a transport command (play=0, pause=1, togglePlayPause=2) to whatever
//     app currently holds the now-playing session. This reaches Spotify, VLC,
//     browser tabs, etc. — anything beyond the app registered with MPRemoteCommandCenter.
//
//   MRMediaRemoteGetNowPlayingApplicationIsPlaying(DispatchQueue, (Bool)->Void)
//     Async callback that returns whether the current now-playing app is actively
//     playing. Used by getVolumeState() so iOS always receives ground-truth
//     isPlaying rather than relying solely on optimistic local toggles.
//
// If dlopen or dlsym fail (sandboxed environment, future macOS restriction), all
// callers get a safe nil/false fallback — the volume path is unaffected.

private enum MRMediaRemoteBridge {
    static let commandPlay: UInt32 = 0
    static let commandPause: UInt32 = 1
    static let commandTogglePlayPause: UInt32 = 2

    typealias SendCommandFn = @convention(c) (UInt32, AnyObject?) -> Void
    typealias GetIsPlayingFn = @convention(c) (AnyObject, @escaping @convention(block) (Bool) -> Void) -> Void

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",
        RTLD_NOW
    )

    static let sendCommand: SendCommandFn? = {
        guard let h = handle, let sym = dlsym(h, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(sym, to: SendCommandFn.self)
    }()

    static let getIsPlayingFn: GetIsPlayingFn? = {
        guard let h = handle, let sym = dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") else { return nil }
        return unsafeBitCast(sym, to: GetIsPlayingFn.self)
    }()

    static func isPlaying() async -> Bool {
        guard let fn = getIsPlayingFn else { return false }
        // Resume exactly once: the private-framework callback may never fire
        // (e.g. restricted sandbox), so race it against a 1 s timeout.
        final class Once: @unchecked Sendable {
            let lock = NSLock()
            private var cont: CheckedContinuation<Bool, Never>?
            func store(_ c: CheckedContinuation<Bool, Never>) {
                lock.lock(); defer { lock.unlock() }
                cont = c
            }
            func resume(_ value: Bool) {
                lock.lock(); defer { lock.unlock() }
                guard let c = cont else { return }
                cont = nil
                c.resume(returning: value)
            }
        }
        let once = Once()
        return await withCheckedContinuation { continuation in
            once.store(continuation)
            fn(DispatchQueue.main as AnyObject) { playing in
                once.resume(playing)
            }
            Task {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                once.resume(false)
            }
        }
    }
}

// MARK: - Error type

enum CommandError: Error, LocalizedError {
    case coreAudioError(OSStatus)
    case noDefaultOutputDevice
    case mrMediaRemoteUnavailable
    case cgEventFailed
    case accessibilityDenied
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .coreAudioError(let status): return "CoreAudio error: \(status)"
        case .noDefaultOutputDevice: return "No default audio output device found."
        case .mrMediaRemoteUnavailable: return "MRMediaRemote private framework could not be loaded."
        case .cgEventFailed: return "CGEvent creation failed."
        case .accessibilityDenied: return "accessibilityDenied: Grant access in System Settings → Privacy & Security → Accessibility."
        case .unknown(let msg): return msg
        }
    }
}

// MARK: - File-private helpers

private extension AudioObjectPropertyAddress {
    static func output(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }
}

private func defaultOutputDeviceID() throws -> AudioObjectID {
    var deviceID: AudioDeviceID = kAudioObjectUnknown
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),
                                            &address, 0, nil, &size, &deviceID)
    guard status == noErr, deviceID != kAudioObjectUnknown else {
        throw CommandError.noDefaultOutputDevice
    }
    return deviceID
}

/// Shared CGEvent key-post helper used by MediaRemoteController, CGEventInjector,
/// and WorkspaceApplicationManager.
private func postKey(keyCode: CGKeyCode, flags: CGEventFlags) throws {
    guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
          let up   = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) else {
        throw CommandError.cgEventFailed
    }
    down.flags = flags
    up.flags   = flags
    down.post(tap: kHIDTap)
    up.post(tap: kHIDTap)
}

// MARK: - osascript runner
//
// Shared by CoreAudioController fallback paths. Kept at file scope so the
// type itself stays stateless.

// Shared guard: NSLock + nil-out ensures exactly one resume regardless of
// whether terminationHandler or onCancel fires first. `launched` prevents
// terminate() on an un-started Process (which raises NSInternalInconsistencyException).
// `buffer` accumulates stdout chunks drained concurrently while the process
// runs — reading only after termination deadlocks if the child fills the
// ~64 KB pipe buffer (child blocks on write, never exits).
private func runOsascript(_ script: String) async throws -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", script]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe

    final class Guard: @unchecked Sendable {
        let lock = NSLock()
        var cont: CheckedContinuation<String, Error>?
        var launched = false
        private var buffer = Data()
        func append(_ data: Data) {
            guard !data.isEmpty else { return }
            lock.lock(); defer { lock.unlock() }
            buffer.append(data)
        }
        func collected() -> Data {
            lock.lock(); defer { lock.unlock() }
            return buffer
        }
        func finish(_ result: Result<String, Error>) {
            lock.lock(); defer { lock.unlock() }
            guard let c = cont else { return }
            cont = nil
            c.resume(with: result)
        }
    }
    let g = Guard()

    return try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
            g.lock.lock()
            g.cont = continuation
            g.lock.unlock()
            // Mirror sendAndWait: if the task was already cancelled when
            // withTaskCancellationHandler entered, onCancel fired before cont
            // was stored — catch that window here.
            if Task.isCancelled {
                g.finish(.failure(CancellationError()))
                return
            }
            let readHandle = pipe.fileHandleForReading
            readHandle.readabilityHandler = { fh in
                let data = fh.availableData
                if data.isEmpty {
                    fh.readabilityHandler = nil  // EOF
                } else {
                    g.append(data)
                }
            }
            process.terminationHandler = { p in
                readHandle.readabilityHandler = nil
                g.append(readHandle.readDataToEndOfFile())
                let output = String(data: g.collected(), encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                g.finish(p.terminationStatus != 0
                    ? .failure(CommandError.unknown(
                        output.isEmpty ? "osascript exited \(p.terminationStatus)" : output))
                    : .success(output))
            }
            do {
                try process.run()
                g.lock.lock(); g.launched = true; g.lock.unlock()
            } catch {
                g.finish(.failure(error))
            }
        }
    } onCancel: {
        g.lock.lock(); let shouldTerminate = g.launched; g.lock.unlock()
        if shouldTerminate { process.terminate() }
        g.finish(.failure(CancellationError()))
    }
}

// MARK: - CoreAudioController

/// AudioControlling adapter. Uses CoreAudio for the hot path; falls back to
/// osascript (~80ms) on CoreAudio error (observed on some USB DACs).
struct CoreAudioController: AudioControlling {

    func getVolumeState() async throws -> VolumeState {
        let deviceID = try defaultOutputDeviceID()

        var volumeScalar: Float32 = 0
        var volumeAddress = AudioObjectPropertyAddress.output(kAudioDevicePropertyVolumeScalar)
        var size = UInt32(MemoryLayout<Float32>.size)
        let volStatus = AudioObjectGetPropertyData(deviceID, &volumeAddress, 0, nil, &size, &volumeScalar)
        if volStatus != noErr {
            return try await volumeStateOsascript()
        }

        var muteValue: UInt32 = 0
        var muteAddress = AudioObjectPropertyAddress.output(kAudioDevicePropertyMute)
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        let muteStatus = AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &muteSize, &muteValue)
        let muted = muteStatus == noErr ? muteValue != 0 : false
        let playing = await MRMediaRemoteBridge.isPlaying()

        return VolumeState(volume: Int(volumeScalar * 100), muted: muted, isPlaying: playing)
    }

    // Returns current CoreAudio volume+mute with the provided isPlaying cache value.
    // Never queries MediaRemote — suitable for hot-path set/adjust responses where
    // the ~40ms MediaRemote round-trip is unacceptable. Falls back to osascript on
    // CoreAudio error (that path does a fresh isPlaying query, which is fine because
    // it is an error branch and latency is not a concern there).
    private func volumeStateFromCache(isPlaying: Bool) async throws -> VolumeState {
        let deviceID = try defaultOutputDeviceID()
        var volumeScalar: Float32 = 0
        var volumeAddress = AudioObjectPropertyAddress.output(kAudioDevicePropertyVolumeScalar)
        var size = UInt32(MemoryLayout<Float32>.size)
        let volStatus = AudioObjectGetPropertyData(deviceID, &volumeAddress, 0, nil, &size, &volumeScalar)
        if volStatus != noErr { return try await volumeStateOsascript() }

        var muteValue: UInt32 = 0
        var muteAddress = AudioObjectPropertyAddress.output(kAudioDevicePropertyMute)
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        let muteStatus = AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &muteSize, &muteValue)
        let muted = muteStatus == noErr ? muteValue != 0 : false
        return VolumeState(volume: Int(volumeScalar * 100), muted: muted, isPlaying: isPlaying)
    }

    func setVolume(_ value: Int, cachedIsPlaying: Bool) async throws -> VolumeState {
        let clamped = max(0, min(100, value))
        let scalar = Float32(clamped) / 100.0
        let deviceID = try defaultOutputDeviceID()

        var address = AudioObjectPropertyAddress.output(kAudioDevicePropertyVolumeScalar)
        var v = scalar
        let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        if status != noErr {
            return try await setVolumeOsascript(clamped)
        }
        return try await volumeStateFromCache(isPlaying: cachedIsPlaying)
    }

    func adjustVolume(delta: Int, cachedIsPlaying: Bool) async throws -> VolumeState {
        // Clamp before the addition — setVolume clamps the sum, but the delta
        // arrives off the wire and an unbounded value traps on Int overflow.
        let step = max(-100, min(100, delta))
        let current = try await volumeStateFromCache(isPlaying: cachedIsPlaying)
        return try await setVolume(current.volume + step, cachedIsPlaying: cachedIsPlaying)
    }

    func toggleMute() async throws -> VolumeState {
        let deviceID = try defaultOutputDeviceID()

        var muteAddress = AudioObjectPropertyAddress.output(kAudioDevicePropertyMute)
        var currentMute: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let getStatus = AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &size, &currentMute)
        if getStatus != noErr {
            return try await toggleMuteOsascript()
        }
        var newMute: UInt32 = currentMute == 0 ? 1 : 0
        let setStatus = AudioObjectSetPropertyData(deviceID, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &newMute)
        if setStatus != noErr {
            return try await toggleMuteOsascript()
        }
        return try await getVolumeState()
    }

    // osascript fallbacks — used when AudioObjectSetPropertyData returns non-zero
    // (observed on some USB DACs). Slower (~80ms) but the user never sees a failure.

    private func volumeStateOsascript() async throws -> VolumeState {
        let output = try await runOsascript("get volume settings")
        let parsed = AppleScriptVolumeParser().parse(output)
        let playing = await MRMediaRemoteBridge.isPlaying()
        return VolumeState(volume: parsed?.volume ?? 50, muted: parsed?.muted ?? false, isPlaying: playing)
    }

    // value is always a clamped Int — no user-controlled string reaches osascript.
    // If that invariant ever changes, interpolation must be sanitised to prevent injection.
    private func setVolumeOsascript(_ value: Int) async throws -> VolumeState {
        _ = try await runOsascript("set volume output volume \(value)")
        return try await volumeStateOsascript()
    }

    private func toggleMuteOsascript() async throws -> VolumeState {
        _ = try await runOsascript("set volume output muted (not (output muted of (get volume settings)))")
        return try await volumeStateOsascript()
    }
}

// MARK: - MediaRemoteController

/// MediaControlling adapter. Play/pause/toggle go through MRMediaRemote;
/// rewind/forward are CGEvent arrow-key presses (the only way to seek 10 s in
/// browser-tab players that don't expose MPRemoteCommandCenter).
struct MediaRemoteController: MediaControlling {

    func mediaPlay() throws {
        try mrSend(MRMediaRemoteBridge.commandPlay)
    }

    func mediaPause() throws {
        try mrSend(MRMediaRemoteBridge.commandPause)
    }

    func mediaTogglePlayPause() throws {
        try mrSend(MRMediaRemoteBridge.commandTogglePlayPause)
    }

    func mediaRewindTen() throws {
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        try postKey(keyCode: 123, flags: [])
    }

    func mediaForwardTen() throws {
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        try postKey(keyCode: 124, flags: [])
    }

    private func mrSend(_ command: UInt32) throws {
        guard let fn = MRMediaRemoteBridge.sendCommand else {
            throw CommandError.mrMediaRemoteUnavailable
        }
        fn(command, nil)
    }
}

// MARK: - CGEventInjector

/// InputInjecting adapter. All synthetic input goes through the HID tap
/// (kHIDTap = CGEventTapLocation 0) so events reach the frontmost app.
struct CGEventInjector: InputInjecting {

    func cursorMove(dx: Double, dy: Double) throws {
        guard dx.isFinite, dy.isFinite else { return }
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        let current = currentMouseLocation()
        guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                  mouseCursorPosition: CGPoint(x: current.x + CGFloat(dx),
                                                               y: current.y + CGFloat(dy)),
                                  mouseButton: .left) else { throw CommandError.cgEventFailed }
        event.post(tap: kHIDTap)
    }

    func cursorLeftClick() throws {
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        let loc = currentMouseLocation()
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: loc, mouseButton: .left),
              let up   = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp,   mouseCursorPosition: loc, mouseButton: .left)
        else { throw CommandError.cgEventFailed }
        down.flags = []; up.flags = []
        down.post(tap: kHIDTap); up.post(tap: kHIDTap)
    }

    func cursorRightClick() throws {
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        let loc = currentMouseLocation()
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .rightMouseDown, mouseCursorPosition: loc, mouseButton: .right),
              let up   = CGEvent(mouseEventSource: nil, mouseType: .rightMouseUp,   mouseCursorPosition: loc, mouseButton: .right)
        else { throw CommandError.cgEventFailed }
        down.post(tap: kHIDTap); up.post(tap: kHIDTap)
    }

    func cursorScroll(dy: Double) throws {
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        guard let scrollDelta = ScrollDeltaClamp.clamp(Float(dy)) else { return }
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                  wheelCount: 1, wheel1: scrollDelta, wheel2: 0, wheel3: 0)
        else { throw CommandError.cgEventFailed }
        event.post(tap: kHIDTap)
    }

    func typeText(_ text: String) throws {
        guard text.count <= 256 else { throw CommandError.unknown("typeText exceeds 256-character limit") }
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        for ch in text { try typeCharacter(String(ch)) }
    }

    func keyCode(_ code: Int, modifiers: Int) throws {
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        guard code >= 0, code <= 0xFFFF else { throw CommandError.unknown("keyCode \(code) out of CGKeyCode range") }
        guard modifiers >= 0 else { throw CommandError.unknown("modifiers \(modifiers) must be non-negative") }
        let flags = CGEventFlags(rawValue: UInt64(modifiers))
        try postKey(keyCode: CGKeyCode(code), flags: flags)
    }

    private func currentMouseLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func typeCharacter(_ str: String) throws {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
              let up   = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
        else { throw CommandError.cgEventFailed }
        let utf16 = Array(str.utf16)
        down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        down.post(tap: kHIDTap); up.post(tap: kHIDTap)
    }
}

// MARK: - WorkspaceApplicationManager

/// ApplicationManaging adapter. App shortcuts are CGEvent key combos (Cmd+digit
/// mapped to slots in the user's browser); Workspace handles activate/quit.
struct WorkspaceApplicationManager: ApplicationManaging {

    func getRunningApps() -> [RunningApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> RunningApp? in
                guard let bid = app.bundleIdentifier,
                      let name = app.localizedName else { return nil }
                return RunningApp(bundleID: bid, name: name, isActive: app.isActive)
            }
    }

    func appLaunch(_ app: AppTarget) throws {
        guard AXIsProcessTrusted() else { throw CommandError.accessibilityDenied }
        switch app {
        case .youtube:    try postKey(keyCode: 20, flags: .maskCommand)
        case .prime:      try postKey(keyCode: 23, flags: .maskCommand)
        case .hbo:        try postKey(keyCode: 22, flags: .maskCommand)
        case .netflix:    try postKey(keyCode: 26, flags: .maskCommand)
        case .disney:     try postKey(keyCode: 28, flags: .maskCommand)
        case .fullscreen: try postKey(keyCode: 3, flags: [])
        }
    }

    @discardableResult
    func appActivate(bundleID: String) -> Bool {
        guard let app = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == bundleID }) else { return false }
        app.activate()
        return true
    }

    @discardableResult
    func appQuit(bundleID: String) -> Bool {
        let matches = NSWorkspace.shared.runningApplications
            .filter { $0.bundleIdentifier == bundleID }
        guard !matches.isEmpty else { return false }
        matches.forEach { $0.terminate() }
        return true
    }
}

// MARK: - SystemDiagnostics

/// DiagnosticsCollecting adapter.
/// Mutable CPU-delta state (lastCPUSample) lives as a file-private global so
/// successive calls yield a meaningful % rather than a lifetime average.
struct SystemDiagnostics: DiagnosticsCollecting {

    func getDiagnosticsReport(connectedPeerCount: Int) -> MacDiagnosticsReport {
        let pi = ProcessInfo.processInfo
        return MacDiagnosticsReport(
            macModel: macModelIdentifier(),
            macSystemVersion: pi.operatingSystemVersionString,
            macAppMemoryMB: macResidentSetSizeMB(),
            macAppCPUPercent: sampleCPUPercent(),
            macPhysicalMemoryMB: pi.physicalMemory / 1024 / 1024,
            macThermalState: mapThermalState(pi.thermalState),
            macProcessorCount: pi.activeProcessorCount,
            macUptimeSeconds: pi.systemUptime,
            macAppUptimeSeconds: Date().timeIntervalSince(appLaunchTime),
            macConnectedPeerCount: connectedPeerCount,
            macCollectedAt: Date()
        )
    }

    // Sample per-process CPU% using proc_pid_rusage (cumulative user+sys nanoseconds).
    // Returns the delta fraction since the previous call × 100 as a percentage.
    // The first call returns 0.0 — it only establishes the baseline.
    private func sampleCPUPercent() -> Double {
        var info = rusage_info_v2()
        let status: Int32 = withUnsafeMutablePointer(to: &info) { ptr in
            // rusage_info_t is void * in C → UnsafeMutableRawPointer? in Swift.
            // proc_pid_rusage expects a pointer to that (void **), so we bind
            // an optional raw pointer and pass its address.
            var raw: rusage_info_t? = UnsafeMutableRawPointer(ptr)
            return proc_pid_rusage(getpid(), RUSAGE_INFO_V2, &raw)
        }
        guard status == 0 else { return 0.0 }

        let cpuNs = info.ri_user_time + info.ri_system_time
        let wallNs = DispatchTime.now().uptimeNanoseconds

        defer { lastCPUSample = CPUSample(cpuNs: cpuNs, wallNs: wallNs) }
        guard let prev = lastCPUSample, wallNs > prev.wallNs else { return 0.0 }

        let deltaCPU  = cpuNs >= prev.cpuNs ? cpuNs - prev.cpuNs : 0
        let deltaWall = wallNs - prev.wallNs
        return min(100.0, Double(deltaCPU) / Double(deltaWall) * 100.0)
    }

    private func macModelIdentifier() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "Unknown" }
        var model = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &model, &size, nil, 0)
        return String(cString: model)
    }

    private func macResidentSetSizeMB() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size
        )
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? UInt64(info.resident_size) / 1024 / 1024 : 0
    }

    private func mapThermalState(_ s: ProcessInfo.ThermalState) -> MacDiagnosticsReport.ThermalState {
        switch s {
        case .nominal:    return .nominal
        case .fair:       return .fair
        case .serious:    return .serious
        case .critical:   return .critical
        @unknown default: return .nominal
        }
    }
}

// MARK: - WiFiIdentity

/// NetworkIdentityProviding adapter. Walks the interface list via getifaddrs
/// to find the AF_LINK address for the Wi-Fi interface name returned by
/// SystemConfiguration. Used during pairing so iOS can store the MAC for
/// Wake-on-LAN.
struct WiFiIdentity: NetworkIdentityProviding {

    func getWiFiMACAddress() -> String? {
        let ifName = wifiInterfaceName()
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return nil }
        defer { freeifaddrs(ifap) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = cursor {
            defer { cursor = ifa.pointee.ifa_next }
            guard let namePtr = ifa.pointee.ifa_name,
                  String(cString: namePtr) == ifName,
                  let addr = ifa.pointee.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_LINK) else { continue }
            let mac = addr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { dlPtr -> String in
                let dl = dlPtr.pointee
                let nlen = Int(dl.sdl_nlen)
                guard dl.sdl_alen == 6 else { return "" }
                return withUnsafeBytes(of: dl.sdl_data) { raw in
                    (nlen ..< nlen + 6).map { String(format: "%02x", raw[$0]) }.joined(separator: ":")
                }
            }
            if !mac.isEmpty { return mac }
        }
        return nil
    }

    private func wifiInterfaceName() -> String {
        guard let ifaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return "en0" }
        for iface in ifaces {
            if SCNetworkInterfaceGetInterfaceType(iface) == kSCNetworkInterfaceTypeIEEE80211 {
                return (SCNetworkInterfaceGetBSDName(iface) as String?) ?? "en0"
            }
        }
        return "en0"
    }
}

// MARK: - DisplayWaker

/// DisplayWaking adapter. Declares a 5-second user-activity assertion so the
/// display powers on. The assertion is released on a background queue after the
/// window passes — leaving it open indefinitely would prevent sleep.
struct DisplayWaker: DisplayWaking {

    func wakeDisplay() {
        var assertionID: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("VolumeRemoteWake" as CFString,
                                         kIOPMUserActiveLocal,
                                         &assertionID)
        let capturedID = assertionID
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5) {
            IOPMAssertionRelease(capturedID)
        }
    }
}
