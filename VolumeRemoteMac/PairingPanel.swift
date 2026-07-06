import AppKit
import SwiftUI
import VolumeRemoteShared

@MainActor
final class PairingPanel {
    static let shared = PairingPanel()
    private var panel: NSPanel?
    private var countdownTask: Task<Void, Never>?
    private init() {}

    func show(pinManager: PinManager) {
        if panel != nil { return } // already showing
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 200),
            styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.title = "VolumeRemote Pairing"
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        let content = PairingPanelView(pinManager: pinManager)
        p.contentView = NSHostingView(rootView: content)
        p.center()
        // Position near top-right (near menu bar)
        if let screen = NSScreen.main {
            let x = screen.visibleFrame.maxX - p.frame.width - 20
            let y = screen.visibleFrame.maxY - p.frame.height - 20
            p.setFrameOrigin(NSPoint(x: x, y: y))
        }
        p.orderFront(nil)
        panel = p
        // Auto-close on expiry
        let expiry = pinManager.expiresAt
        countdownTask = Task { [weak self] in
            guard let expiry else { return }
            let delay = expiry.timeIntervalSinceNow
            guard delay > 0 else { return }
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            await MainActor.run { self?.close() }
        }
    }

    func close() {
        countdownTask?.cancel()
        countdownTask = nil
        panel?.close()
        panel = nil
    }
}

struct PairingPanelView: View {
    @ObservedObject var pinManager: PinManager
    @State private var secondsLeft: Int = 60

    var body: some View {
        VStack(spacing: 16) {
            Text("Pairing Request")
                .font(.headline)
            if let name = pinManager.displayDeviceName {
                Text(name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let pin = pinManager.currentPIN, !pinManager.isExpired {
                Text(pin)
                    .font(.system(size: 40, weight: .bold, design: .monospaced))
                    .tracking(8)
            } else {
                Text("Expired")
                    .foregroundStyle(.secondary)
            }
            Text("Enter this PIN on your iPhone")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let expiry = pinManager.expiresAt {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let secs = max(0, Int(expiry.timeIntervalSinceNow))
                    Text("Expires in \(secs)s")
                        .font(.caption2)
                        .foregroundStyle(secs < 15 ? .red : .secondary)
                }
            }
        }
        .padding(24)
        .frame(width: 280)
    }
}
