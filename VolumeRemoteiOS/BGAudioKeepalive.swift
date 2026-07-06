#if os(iOS)
import Foundation
import AVFoundation
import AudioToolbox

// Keeps the process alive in the background via UIBackgroundModes:audio.
// AudioQueue silence loop — no AVAudioEngine, no audio file.
final class BGAudioKeepalive {

    private var queue: AudioQueueRef?
    private var buffer: AudioQueueBufferRef?
    private var started = false

    // 8 kHz mono Int16: smallest format mediaserverd accepts without resampling. 256 frames = 32 ms.
    private static let sampleRate: Float64 = 8000
    private static let frameCount: UInt32 = 256
    private static let bytesPerFrame: UInt32 = 2

    /// Re-asserts the .playback session after another component (e.g. PhoneVolumeMonitor)
    /// calls setActive(false). Safe to call when already active — setActive is idempotent.
    func restoreSession() {
        guard started else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true, options: [])
    }

    func stop() {
        guard started else { return }
        if let q = queue {
            AudioQueueStop(q, true)
            AudioQueueDispose(q, true)
            queue = nil
            buffer = nil
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        started = false
    }

    func start() {
        guard !started else { return }
        started = true

        // .playback + UIBackgroundModes:audio keeps the process alive when screen locks.
        // .mixWithOthers avoids ducking Music/Podcasts/calls.
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true, options: [])
        } catch {
            started = false
            return
        }

        var format = AudioStreamBasicDescription(
            mSampleRate: Self.sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: Self.bytesPerFrame,
            mFramesPerPacket: 1,
            mBytesPerFrame: Self.bytesPerFrame,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 16,
            mReserved: 0
        )

        // nil run loop = AudioToolbox's internal thread, off main.
        let selfRef = Unmanaged.passUnretained(self).toOpaque()
        var newQueue: AudioQueueRef?
        guard AudioQueueNewOutput(
            &format,
            BGAudioKeepalive.renderCallback,
            selfRef,
            nil, nil, 0,
            &newQueue
        ) == noErr, let q = newQueue else {
            started = false
            return
        }
        queue = q

        let byteSize = Self.frameCount * Self.bytesPerFrame
        var buf: AudioQueueBufferRef?
        guard AudioQueueAllocateBuffer(q, byteSize, &buf) == noErr, let b = buf else {
            AudioQueueDispose(q, true)
            queue = nil
            started = false
            return
        }
        buffer = b
        memset(b.pointee.mAudioData, 0, Int(byteSize))
        b.pointee.mAudioDataByteSize = byteSize

        AudioQueueEnqueueBuffer(q, b, 0, nil)
        guard AudioQueueStart(q, nil) == noErr else {
            AudioQueueDispose(q, true)
            queue = nil
            buffer = nil
            started = false
            return
        }
    }

    // Re-enqueues the same zeroed buffer; no Swift state access from C callback.
    private static let renderCallback: AudioQueueOutputCallback = { _, queueRef, bufferRef in
        bufferRef.pointee.mAudioDataByteSize = bufferRef.pointee.mAudioDataBytesCapacity
        AudioQueueEnqueueBuffer(queueRef, bufferRef, 0, nil)
    }

    deinit {
        if let q = queue { AudioQueueDispose(q, true) }
    }
}
#endif
