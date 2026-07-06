#if os(iOS)
import AVFoundation

/// Observes AVAudioSession.outputVolume via KVO and fires a debounced callback
/// whenever the iPhone's physical volume buttons change system volume.
///
/// Automatically re-arms after AVAudioSession interruptions (phone calls, Siri,
/// other apps taking audio focus) so the user never needs to re-toggle mirror mode.
final class PhoneVolumeMonitor {

    private var observation: NSKeyValueObservation?
    private var debounceWork: DispatchWorkItem?
    private var lastSentVolume: Float = -1.0
    private let onChange: (Float) -> Void

    init(onChange: @escaping (Float) -> Void) {
        self.onChange = onChange
    }

    /// Idempotent — safe to call multiple times (e.g. on every foreground transition).
    /// The shared AVAudioSession is owned by BGAudioKeepalive (.playback, always active);
    /// this monitor must never change its category or active state — setting .ambient or
    /// setActive(false) here kills background execution and widget command delivery.
    func start() {
        observation?.invalidate()
        observation = nil

        observation = AVAudioSession.sharedInstance().observe(
            \.outputVolume,
            options: [.new]
        ) { [weak self] _, change in
            guard let self, let newValue = change.newValue else { return }
            self.handleVolumeChange(newValue)
        }

        NotificationCenter.default.removeObserver(self,
            name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance())
    }

    func stop() {
        NotificationCenter.default.removeObserver(self,
            name: AVAudioSession.interruptionNotification, object: nil)
        observation?.invalidate()
        observation = nil
        debounceWork?.cancel()
        debounceWork = nil
        lastSentVolume = -1.0
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeRaw),
            type == .ended
        else { return }
        DispatchQueue.main.async { [weak self] in self?.start() }
    }

    private func handleVolumeChange(_ newVolume: Float) {
        guard abs(newVolume - lastSentVolume) > 0.009 else { return }

        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.lastSentVolume = newVolume
            DispatchQueue.main.async { self.onChange(newVolume) }
        }
        debounceWork = work
        DispatchQueue.global(qos: .userInitiated).asyncAfter(
            deadline: .now() + 0.08,
            execute: work
        )
    }
}
#endif
