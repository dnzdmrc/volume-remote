import SwiftUI

@main
struct VolumeRemoteiOSApp: App {
    @StateObject private var appState = iOSAppState()

    var body: some Scene {
        WindowGroup {
            RemoteView(vm: appState.remoteVM)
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

