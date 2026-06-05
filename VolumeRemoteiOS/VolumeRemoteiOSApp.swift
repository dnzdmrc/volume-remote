import SwiftUI
import VolumeRemoteViewModel

@main
struct VolumeRemoteiOSApp: App {
    @StateObject private var appState = iOSAppState()
    @State private var theme = AppTheme()

    var body: some Scene {
        WindowGroup {
            MainTabView(remoteVM: appState.remoteVM, settingsVM: appState.settingsVM, deckVM: appState.deckVM)
                .environment(theme)
                .preferredColorScheme(theme.colorScheme)
                .onReceive(
                    NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
                ) { _ in
                    appState.setForegrounded(true)
                }
                .onReceive(
                    NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
                ) { _ in
                    appState.setForegrounded(false)
                }
        }
    }
}

struct MainTabView: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var remoteVM: RemoteViewModel
    @ObservedObject var settingsVM: SettingsViewModel
    @ObservedObject var deckVM: DeckViewModel

    init(remoteVM: RemoteViewModel, settingsVM: SettingsViewModel, deckVM: DeckViewModel) {
        self.remoteVM = remoteVM
        self.settingsVM = settingsVM
        self.deckVM = deckVM
    }

    var body: some View {
        TabView {
            RemoteView(vm: remoteVM)
                .tabItem { Label("Remote", systemImage: "tv.remote.fill") }
                .tag(0)

            Text("Coming soon")
                .tabItem { Label("Trackpad", systemImage: "cursorarrow") }
                .tag(1)

            DeckView(vm: deckVM)
                .tabItem { Label("Deck", systemImage: "rectangle.grid.3x2") }
                .tag(2)

            SettingsView(vm: settingsVM, mirrorMode: Binding(get: { settingsVM.mirrorMode }, set: { settingsVM.mirrorMode = $0 }))
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(3)
        }
        .tint(ds.accent)
    }
}

