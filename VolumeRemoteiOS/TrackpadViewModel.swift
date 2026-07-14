import SwiftUI
import Combine
import VolumeRemoteViewModel
import VolumeRemoteShared

@MainActor
final class TrackpadViewModel: ObservableObject {

    @Published var typeBuffer: String = ""
    @Published var statusLabel: String = "Touch to move cursor"
    @Published var showKeyboard: Bool = false
    @Published var dotPosition: CGPoint = .zero
    @Published var dotVisible: Bool = false
    @Published var errorBanner: ErrorBanner?

    private let remote: any TrackpadControlling & SystemControlling
    private let textQueue = TextSendQueue()

    init(remote: any TrackpadControlling & SystemControlling) {
        self.remote = remote
    }

    // Sync fast-path: bypasses async/await so gesture and send happen in the same RunLoop turn.
    var cursorSendSync: ((Float, Float) -> Void)?

    func cursorIdle() {
        dotVisible  = false
        statusLabel = "Touch to move cursor"
    }

    // Drops all queued (not yet dispatched) keystrokes. Call on disconnect/session
    // change so stale keystrokes cannot hit a rapid reconnect.
    func clearQueue() {
        textQueue.clear()
        typeBuffer = ""
    }

    private func showError(_ error: Error) {
        guard let banner = mapToErrorBanner(error) else { return }
        errorBanner = banner
        if banner.severity == .transient {
            let id = banner.id
            Task {
                try? await Task.sleep(nanoseconds: Timings.transientBannerNs)
                if errorBanner?.id == id { errorBanner = nil }
            }
        }
    }

    func leftClick() {
        statusLabel = "Click"
        Task {
            do {
                try await remote.cursorLeftClick()
            } catch {
                showError(error)
            }
            try? await Task.sleep(nanoseconds: Timings.statusResetNs)
            if statusLabel == "Click" { statusLabel = "Touch to move cursor" }
        }
    }

    func rightClick() {
        statusLabel = "Right Click"
        Task {
            do {
                try await remote.cursorRightClick()
            } catch {
                showError(error)
            }
            try? await Task.sleep(nanoseconds: Timings.statusResetNs)
            if statusLabel == "Right Click" { statusLabel = "Touch to move cursor" }
        }
    }

    func scroll(dy: Float) {
        Task { try? await remote.cursorScroll(dy: dy) }
    }

    func appendText(_ text: String) {
        typeBuffer += text
        textQueue.enqueue { [weak self] in
            guard let self else { return }
            var remaining = text
            while !remaining.isEmpty {
                let chunk = String(remaining.prefix(256))
                remaining = String(remaining.dropFirst(chunk.count))
                do {
                    try await self.remote.typeText(chunk)
                } catch {
                    self.showError(error)
                    break
                }
            }
        }
    }

    func backspace() {
        if !typeBuffer.isEmpty { typeBuffer.removeLast() }
        textQueue.enqueue { [weak self] in
            guard let self else { return }
            do { try await self.remote.keyCode(51, modifiers: 0) } catch { self.showError(error) }
        }
    }

    func clearBuffer() {
        typeBuffer = ""
    }

    func pressReturn() {
        textQueue.enqueue { [weak self] in
            guard let self else { return }
            do { try await self.remote.keyCode(36, modifiers: 0) } catch { self.showError(error) }
        }
        clearBuffer()
    }

    func pressEscape() {
        clearBuffer()
        textQueue.enqueue { [weak self] in
            guard let self else { return }
            do { try await self.remote.keyCode(53, modifiers: 0) } catch { self.showError(error) }
        }
    }

    func pressTab() {
        typeBuffer += "\t"
        textQueue.enqueue { [weak self] in
            guard let self else { return }
            do { try await self.remote.keyCode(48, modifiers: 0) } catch { self.showError(error) }
        }
    }

    func pressArrow(code: Int) {
        textQueue.enqueue { [weak self] in
            guard let self else { return }
            do { try await self.remote.keyCode(code, modifiers: 0) } catch { self.showError(error) }
        }
    }

    func toggleKeyboard() {
        showKeyboard.toggle()
    }
}
