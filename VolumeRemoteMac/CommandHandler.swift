import Foundation
import CoreAudio
import VolumeRemoteShared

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
        return await withCheckedContinuation { continuation in
            fn(DispatchQueue.main as AnyObject) { playing in
                continuation.resume(returning: playing)
            }
        }
    }
}

enum CommandError: Error, LocalizedError {
    case coreAudioError(OSStatus)
    case noDefaultOutputDevice
    case mrMediaRemoteUnavailable
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .coreAudioError(let status): return "CoreAudio error: \(status)"
        case .noDefaultOutputDevice: return "No default audio output device found."
        case .mrMediaRemoteUnavailable: return "MRMediaRemote private framework could not be loaded."
        case .unknown(let msg): return msg
        }
    }
}

struct CommandHandler {

    func getVolumeState() async throws -> VolumeState {
        let deviceID = try defaultOutputDeviceID()

        var volumeScalar: Float32 = 0
        var volumeAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(MemoryLayout<Float32>.size)
        let volStatus = AudioObjectGetPropertyData(deviceID, &volumeAddress, 0, nil, &size, &volumeScalar)
        if volStatus != noErr {
            return try await volumeStateOsascript()
        }

        var muteValue: UInt32 = 0
        var muteAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        let muteStatus = AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &muteSize, &muteValue)
        let muted = muteStatus == noErr ? muteValue != 0 : false
        let playing = await MRMediaRemoteBridge.isPlaying()

        return VolumeState(volume: Int(volumeScalar * 100), muted: muted, isPlaying: playing)
    }

    func setVolume(_ value: Int) async throws -> VolumeState {
        let clamped = max(0, min(100, value))
        let scalar = Float32(clamped) / 100.0
        let deviceID = try defaultOutputDeviceID()

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var v = scalar
        let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        if status != noErr {
            return try await setVolumeOsascript(clamped)
        }
        return try await getVolumeState()
    }

    func adjustVolume(delta: Int) async throws -> VolumeState {
        let current = try await getVolumeState()
        return try await setVolume(current.volume + delta)
    }

    func toggleMute() async throws -> VolumeState {
        let deviceID = try defaultOutputDeviceID()

        var muteAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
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

    func mediaPlay() throws { try mrSend(MRMediaRemoteBridge.commandPlay) }
    func mediaPause() throws { try mrSend(MRMediaRemoteBridge.commandPause) }
    func mediaTogglePlayPause() throws { try mrSend(MRMediaRemoteBridge.commandTogglePlayPause) }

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

    private func mrSend(_ command: UInt32) throws {
        guard let fn = MRMediaRemoteBridge.sendCommand else {
            throw CommandError.mrMediaRemoteUnavailable
        }
        fn(command, nil)
    }

    // osascript fallbacks — used when AudioObjectSetPropertyData returns non-zero
    // (observed on some USB DACs). Slower (~80ms) but the user never sees a failure.

    private func runOsascript(_ script: String) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        // Shared guard: NSLock + nil-out ensures exactly one resume regardless of
        // whether terminationHandler or onCancel fires first. `launched` prevents
        // terminate() on an un-started Process (which raises NSInternalInconsistencyException).
        final class Guard: @unchecked Sendable {
            let lock = NSLock()
            var cont: CheckedContinuation<String, Error>?
            var launched = false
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
                process.terminationHandler = { p in
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    let output = String(data: data, encoding: .utf8)?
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

    private func volumeStateOsascript() async throws -> VolumeState {
        let output = try await runOsascript("get volume settings")
        var vol = 50
        var muted = false
        for part in output.components(separatedBy: ",") {
            let kv = part.trimmingCharacters(in: .whitespaces).components(separatedBy: ":")
            if kv.count == 2 {
                let key = kv[0].trimmingCharacters(in: .whitespaces)
                let val = kv[1].trimmingCharacters(in: .whitespaces)
                if key == "output volume", let n = Int(val) { vol = n }
                if key == "output muted" { muted = val == "true" }
            }
        }
        let playing = await MRMediaRemoteBridge.isPlaying()
        return VolumeState(volume: vol, muted: muted, isPlaying: playing)
    }

    private func setVolumeOsascript(_ value: Int) async throws -> VolumeState {
        _ = try await runOsascript("set volume output volume \(value)")
        return try await volumeStateOsascript()
    }

    private func toggleMuteOsascript() async throws -> VolumeState {
        _ = try await runOsascript("set volume output muted (not (output muted of (get volume settings)))")
        return try await volumeStateOsascript()
    }
}
