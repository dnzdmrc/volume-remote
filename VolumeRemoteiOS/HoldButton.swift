import SwiftUI

struct HoldButton<Label: View>: View {
    let onBegin: () -> Void
    let onEnd: () -> Void
    let label: () -> Label

    var body: some View {
        label()
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in }
                    .onEnded { _ in onEnd() }
            )
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.001)
                    .onChanged { _ in onBegin() }
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                onBegin()
                onEnd()
            }
    }
}
