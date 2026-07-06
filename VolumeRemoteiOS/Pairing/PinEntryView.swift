import SwiftUI

struct PinEntryView: View {
    @Environment(AppTheme.self) var ds
    let macName: String
    let attemptsLeft: Int?     // nil = no error yet; 0 = locked implied by isLocked
    let isLocked: Bool
    var timedOut: Bool = false
    let onSubmit: (String) -> Void

    @State private var digits: [String] = ["", "", "", ""]
    @State private var activeIndex: Int = 0
    @FocusState private var isFocused: Bool

    private var enteredPIN: String { digits.joined() }
    private var isComplete: Bool { digits.allSatisfy { $0.count == 1 } }

    var body: some View {
        ZStack {
            ds.background.ignoresSafeArea()
            VStack(spacing: 32) {
                Spacer()

                // Title
                VStack(spacing: 8) {
                    Text("Pair with")
                        .font(.system(size: 15, design: ds.fontDesign))
                        .foregroundStyle(ds.fg2)
                    Text(macName)
                        .font(.system(size: 24, weight: .semibold, design: ds.fontDesign))
                        .foregroundStyle(ds.fg)
                }

                // 4-digit display
                HStack(spacing: 16) {
                    ForEach(0..<4, id: \.self) { i in
                        ZStack {
                            Circle()
                                .strokeBorder(circleColor(index: i), lineWidth: 2)
                                .background(
                                    Circle().fill(digits[i].isEmpty ? ds.surface : ds.accent2)
                                )
                                .frame(width: 56, height: 56)
                            if !digits[i].isEmpty {
                                Text("•")
                                    .font(.system(size: 28, weight: .bold))
                                    .foregroundStyle(ds.fg)
                            }
                        }
                    }
                }

                // Status / error
                if isLocked {
                    Text("Too many attempts. Tap the Mac menu bar icon to reset.")
                        .font(.system(size: 14, design: ds.fontDesign))
                        .foregroundStyle(ds.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                } else if timedOut {
                    Text("The Mac didn't respond — check the PIN on its screen and try again")
                        .font(.system(size: 14, design: ds.fontDesign))
                        .foregroundStyle(ds.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                } else if let attempts = attemptsLeft, attempts < 3 {
                    Text("Wrong PIN — \(attempts) attempt\(attempts == 1 ? "" : "s") left")
                        .font(.system(size: 14, design: ds.fontDesign))
                        .foregroundStyle(ds.danger)
                }

                // Hidden text field drives keyboard
                TextField("", text: Binding(
                    get: { enteredPIN },
                    set: { handleInput($0) }
                ))
                .keyboardType(.numberPad)
                .focused($isFocused)
                .frame(width: 1, height: 1)
                .opacity(0.01)

                // Number pad tap target (fallback UI if text field focus doesn't show keyboard)
                if !isLocked {
                    Button {
                        isFocused = true
                    } label: {
                        Text("Tap to enter PIN")
                            .font(.system(size: 15, design: ds.fontDesign))
                            .foregroundStyle(ds.fg2)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(ds.surface, in: RoundedRectangle(cornerRadius: ds.buttonRadius))
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 32)
        }
        .onAppear { isFocused = true }
    }

    private func circleColor(index: Int) -> Color {
        if isLocked { return ds.danger }
        if attemptsLeft != nil && (attemptsLeft ?? 3) < 3 { return ds.danger }
        return index == activeIndex ? ds.accentDeep : ds.hairline
    }

    private func handleInput(_ raw: String) {
        // Strip non-digits, limit to 4
        let filtered = raw.filter { $0.isNumber }
        let trimmed = String(filtered.prefix(4))
        for i in 0..<4 {
            digits[i] = i < trimmed.count ? String(trimmed[trimmed.index(trimmed.startIndex, offsetBy: i)]) : ""
        }
        activeIndex = min(trimmed.count, 3)
        if trimmed.count == 4 {
            isFocused = false
            onSubmit(trimmed)
            // Reset digits for re-entry if rejected
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                digits = ["", "", "", ""]
                activeIndex = 0
                isFocused = true
            }
        }
    }
}
