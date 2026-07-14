#if os(iOS)
import AVFoundation

/// Observes AVAudioSession.outputVolume via KVO and fires a debounced callback
/// whenever the iPhone's physical volume buttons change system volume.
///
/// Automatically re-arms after AVAudioSession interruptions (phone calls, Siri,
/// other apps taking audio focus) so the user never needs to re-toggle mirror mode.
///
/// All mutable state and callbacks are @MainActor-isolated. KVO and interruption
/// callbacks hop onto the main actor via Task { @MainActor ... } before touching
/// any stored properties.
@MainActor
final class PhoneVolumeMonitor {

    private var observation: NSKeyValueObservation?
    private var debounceTask: Task<Void, Never>?
    private var lastSentVolume: Float = -1.0
    private let onChange: (Float) -> Void

    init(onChange: @escaping (Float) -> Void) {
        self.onChange = onChange
    }

    /// Idempotent — safe to call multiple times (e.g. on every foreground transition).
    func start() {
        observation?.invalidate()
        observation = nil

        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)

        observation = AVAudioSession.sharedInstance().observe(
            \.outputVolume,
            options: [.new]
        ) { [weak self] _, change in
            guard let newValue = change.newValue else { return }
            // KVO fires on an arbitrary queue; hop to main actor before touching state.
            Task { @MainActor [weak self] in self?.handleVolumeChange(newValue) }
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
        debounceTask?.cancel()
        debounceTask = nil
        lastSentVolume = -1.0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeRaw),
            type == .ended
        else { return }
        // Interruption notifications arrive on main; hop explicitly for clarity.
        Task { @MainActor [weak self] in self?.start() }
    }

    private func handleVolumeChange(_ newVolume: Float) {
        guard abs(newVolume - lastSentVolume) > 0.009 else { return }
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled else { return }
            lastSentVolume = newVolume
            onChange(newVolume)
        }
    }
}
#endif
