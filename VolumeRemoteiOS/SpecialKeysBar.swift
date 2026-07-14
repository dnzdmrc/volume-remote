import SwiftUI

struct SpecialKeysBar: View {
    @ObservedObject var vm: TrackpadViewModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SpecialKey(label: "Esc",  symbol: nil)  { vm.pressEscape() }
                    .accessibilityLabel("Escape")
                SpecialKey(label: "Tab",  symbol: nil)  { vm.pressTab() }
                    .accessibilityLabel("Tab")
                SpecialKey(label: nil,    symbol: "delete.left.fill") { vm.backspace() }
                    .accessibilityLabel("Delete")
                SpecialKey(label: nil,    symbol: "return")           { vm.pressReturn() }
                    .accessibilityLabel("Return")
            }
            HStack(spacing: 8) {
                SpecialKey(label: nil, symbol: "arrow.left")  { vm.pressArrow(code: 123) }
                    .accessibilityLabel("Left arrow")
                SpecialKey(label: nil, symbol: "arrow.up")    { vm.pressArrow(code: 126) }
                    .accessibilityLabel("Up arrow")
                SpecialKey(label: nil, symbol: "arrow.down")  { vm.pressArrow(code: 125) }
                    .accessibilityLabel("Down arrow")
                SpecialKey(label: nil, symbol: "arrow.right") { vm.pressArrow(code: 124) }
                    .accessibilityLabel("Right arrow")
            }
        }
    }
}

private struct SpecialKey: View {
    @Environment(AppTheme.self) var ds
    let label: String?
    let symbol: String?
    let action: () -> Void

    @State private var pressed = false

    var body: some View {
        Button(action: action) {
            Group {
                if let sym = symbol {
                    Image(systemName: sym)
                        .font(.system(size: 16, weight: .medium, design: ds.fontDesign))
                } else if let lbl = label {
                    Text(lbl)
                        .font(.system(size: 14, weight: .medium, design: ds.fontDesign))
                }
            }
            .foregroundColor(ds.fg)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(pressed ? ds.surface2 : ds.surface)
            .cornerRadius(ds.chipRadius)
            .overlay(
                RoundedRectangle(cornerRadius: ds.chipRadius)
                    .stroke(ds.hairline, lineWidth: 0.5)
            )
            .scaleEffect(pressed ? 0.94 : 1.0)
        }
        .buttonStyle(KeyPressStyle(pressed: $pressed))
        .animation(.easeInOut(duration: 0.1), value: pressed)
    }
}

private struct KeyPressStyle: ButtonStyle {
    @Binding var pressed: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, newVal in pressed = newVal }
    }
}
