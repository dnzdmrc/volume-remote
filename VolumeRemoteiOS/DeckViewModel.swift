import SwiftUI
import VolumeRemoteShared
import VolumeRemoteViewModel

struct DeckAction: Identifiable {
    let id: String
    let label: String
    let shortcut: String
    let icon: String
    let keyCode: Int
    let modifiers: Int
}

let deckPresets: [DeckAction] = [
    DeckAction(id: "missionControl", label: "Mission Control", shortcut: "⌃↑",    icon: "square.grid.2x2",                     keyCode: 126, modifiers: 2359296),
    DeckAction(id: "appWindows",     label: "App Windows",     shortcut: "⌃↓",    icon: "square.stack",                        keyCode: 125, modifiers: 2359296),
    DeckAction(id: "spotlight",      label: "Spotlight",        shortcut: "⌘ ␣",   icon: "magnifyingglass",                     keyCode: 49,  modifiers: 1048576),
    DeckAction(id: "screenshotFull", label: "Screenshot",       shortcut: "⌘⇧3",   icon: "camera",                              keyCode: 20,  modifiers: 1179648),
    DeckAction(id: "screenshotArea", label: "Area Shot",        shortcut: "⌘⇧4",   icon: "crop",                                keyCode: 21,  modifiers: 1179648),
    DeckAction(id: "lockScreen",     label: "Lock Screen",      shortcut: "⌃⌘Q",   icon: "lock.fill",                           keyCode: 12,  modifiers: 1310720),
    DeckAction(id: "fullscreen",     label: "Fullscreen",       shortcut: "⌃⌘F",   icon: "arrow.up.left.and.arrow.down.right",  keyCode: 3,   modifiers: 1310720),
    DeckAction(id: "forceQuit",      label: "Force Quit",       shortcut: "⌘⌥⎋",   icon: "xmark.app",                           keyCode: 53,  modifiers: 1572864),
    DeckAction(id: "hideApp",        label: "Hide App",         shortcut: "⌘H",    icon: "eye.slash",                           keyCode: 4,   modifiers: 1048576),
    DeckAction(id: "minimize",       label: "Minimize",         shortcut: "⌘M",    icon: "minus.square",                        keyCode: 46,  modifiers: 1048576),
    DeckAction(id: "closeTab",       label: "Close Tab",        shortcut: "⌘W",    icon: "xmark.circle",                        keyCode: 13,  modifiers: 1048576),
    DeckAction(id: "newTab",         label: "New Tab",          shortcut: "⌘T",    icon: "plus.square",                         keyCode: 17,  modifiers: 1048576),
]

@MainActor
final class DeckViewModel: ObservableObject {

    @Published var errorBanner: ErrorBanner?
    @Published var runningApps: [RunningApp] = []
    @Published var runningAppsLoading: Bool = false
    @Published var runningAppsStale: Bool = false
    @Published var selectedAppIndex: Int = 0

    private let remote: any SystemControlling
    private var loadTask: Task<Void, Never>?
    private var pendingReload = false

    init(remote: any SystemControlling) {
        self.remote = remote
    }

    func fire(_ action: DeckAction) {
        Task {
            do {
                try await remote.keyCode(action.keyCode, modifiers: action.modifiers)
            } catch {
                showError(error)
            }
        }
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

    func loadRunningApps() {
        if runningAppsLoading {
            pendingReload = true
            return
        }
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            self.runningAppsLoading = true
            self.runningAppsStale = false
            do {
                let apps = try await self.remote.runningAppsGet()
                guard !Task.isCancelled else { return }
                let oldName = self.currentSelectedName()
                self.runningApps = apps
                self.runningAppsStale = false
                if let oldName, let newIdx = apps.firstIndex(where: { $0.name == oldName }) {
                    self.selectedAppIndex = newIdx
                } else if let activeIdx = apps.firstIndex(where: { $0.isActive }) {
                    self.selectedAppIndex = activeIdx
                } else {
                    self.selectedAppIndex = 0
                }
            } catch {
                if !self.runningApps.isEmpty { self.runningAppsStale = true }
            }
            self.runningAppsLoading = false
            if self.pendingReload {
                self.pendingReload = false
                self.loadRunningApps()
            }
        }
    }

    func activateApp(_ app: RunningApp) {
        Task { do { try await remote.appActivate(bundleID: app.bundleID) } catch { showError(error) } }
    }

    func quitApp(_ app: RunningApp) {
        Task {
            do {
                try await remote.appQuit(bundleID: app.bundleID)
                try? await Task.sleep(nanoseconds: Timings.postQuitReloadNs)
                loadRunningApps()
            } catch {
                showError(error)
            }
        }
    }

    private func currentSelectedName() -> String? {
        guard runningApps.indices.contains(selectedAppIndex) else { return nil }
        return runningApps[selectedAppIndex].name
    }
}
