import SwiftUI

@main
struct VolumeRemoteiOSApp: App {
    @StateObject private var appState = iOSAppState()
    @State private var theme = AppTheme()

    var body: some Scene {
        WindowGroup {
            RemoteView(vm: appState.remoteVM)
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

