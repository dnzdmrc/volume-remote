import SwiftUI
import VolumeRemoteViewModel

@main
struct VolumeRemoteiOSApp: App {
    @StateObject private var appState = iOSAppState()
    @State private var theme = AppTheme()

    var body: some Scene {
        WindowGroup {
            MainTabView(remoteVM: appState.remoteVM, remote: appState.controller)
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
    @StateObject private var settingsVM: SettingsViewModel

    init(remoteVM: RemoteViewModel, remote: any RemoteControlling) {
        self.remoteVM = remoteVM
        _settingsVM = StateObject(wrappedValue: SettingsViewModel(remote: remote))
    }

    var body: some View {
        TabView {
            RemoteView(vm: remoteVM)
                .tabItem { Label("Remote", systemImage: "tv.remote.fill") }
                .tag(0)

            Text("Coming soon")
                .tabItem { Label("Trackpad", systemImage: "cursorarrow") }
                .tag(1)

            Text("Coming soon")
                .tabItem { Label("Deck", systemImage: "rectangle.grid.3x2") }
                .tag(2)

            SettingsView(vm: settingsVM, mirrorMode: Binding(get: { settingsVM.mirrorMode }, set: { settingsVM.mirrorMode = $0 }))
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(3)
        }
        .tint(ds.accent)
    }
}

