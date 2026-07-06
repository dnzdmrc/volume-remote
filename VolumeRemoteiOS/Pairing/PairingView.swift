import SwiftUI

struct PairingView: View {
    @Environment(AppTheme.self) var ds
    let state: iOSAppState.PairingState
    let onSubmit: (String) -> Void

    var body: some View {
        switch state {
        case .pinRequired(let macName):
            PinEntryView(
                macName: macName,
                attemptsLeft: nil,
                isLocked: false,
                onSubmit: onSubmit
            )
            .environment(ds)

        case .pinRejected(let macName, let attemptsLeft):
            PinEntryView(
                macName: macName,
                attemptsLeft: attemptsLeft,
                isLocked: false,
                onSubmit: onSubmit
            )
            .environment(ds)

        case .pinTimeout(let macName):
            PinEntryView(
                macName: macName,
                attemptsLeft: nil,
                isLocked: false,
                timedOut: true,
                onSubmit: onSubmit
            )
            .environment(ds)

        case .pinLocked(let macName):
            PinEntryView(
                macName: macName,
                attemptsLeft: 0,
                isLocked: true,
                onSubmit: { _ in }
            )
            .environment(ds)

        case .idle, .paired:
            EmptyView()
        }
    }
}
