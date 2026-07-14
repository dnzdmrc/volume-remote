import SwiftUI

extension SettingsView {

    // MARK: — Appearance (skin picker + cute toggle)

    var appearanceSection: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Appearance")
                    .font(.system(size: ds.sectionTitleSize, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                Spacer()
            }
            cuteModeToggleCard
            if !ds.cuteMode {
                HStack(spacing: 10) {
                    ForEach(Skin.allCases, id: \.rawValue) { skin in
                        skinCard(skin)
                    }
                }
            }
        }
    }

    var cuteModeToggleCard: some View {
        Button(action: {
            withAnimation(ds.springAnimation) { ds.cuteMode.toggle() }
        }) {
            HStack(spacing: 14) {
                if ds.cuteMode {
                    MascotView(size: 52)
                } else {
                    ZStack {
                        Circle()
                            .fill(Color(hex: "F2C6D2").opacity(0.25))
                            .frame(width: 48, height: 48)
                        Text("✿")
                            .font(.system(size: 22))
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(ds.cuteMode ? "cute mode ♡" : "Cute Mode")
                        .font(ds.cuteMode
                              ? .system(size: 17, design: .serif).italic()
                              : .system(size: 17, weight: .semibold))
                        .foregroundColor(ds.fg)
                    Text(ds.cuteMode
                         ? "cozy pastel vibes ✿"
                         : "Switch to a pastel, sticker-style theme")
                        .font(.system(size: ds.captionSize + 1,
                                      design: ds.cuteMode ? .serif : .default))
                        .italic(ds.cuteMode)
                        .foregroundColor(ds.fg2)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { ds.cuteMode },
                    set: { v in withAnimation(ds.springAnimation) { ds.cuteMode = v } }
                ))
                .labelsHidden()
                .allowsHitTesting(false)
            }
            .padding(14)
            .background {
                if ds.cuteMode {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(ds.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(ds.fg, lineWidth: 2)
                        )
                        .shadow(color: ds.fg.opacity(0.14), radius: 0, x: 0, y: 3)
                } else {
                    RoundedRectangle(cornerRadius: ds.buttonRadius, style: .continuous)
                        .fill(ds.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: ds.buttonRadius, style: .continuous)
                                .stroke(ds.hairline, lineWidth: 0.5)
                        )
                }
            }
        }
        .buttonStyle(.plain)
    }

    func skinCard(_ skin: Skin) -> some View {
        let isSelected = ds.skin == skin
        return Button(action: {
            withAnimation(.easeInOut(duration: 0.2)) { ds.skin = skin }
        }) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(skin.previewBackground)
                        .frame(height: 52)
                    Circle()
                        .trim(from: 0, to: 0.65)
                        .stroke(skin.previewAccent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 28, height: 28)
                        .rotationEffect(.degrees(-90))
                        .padding(6)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(skin.previewAccent.opacity(0.45))
                        .frame(width: 24, height: 4)
                        .padding(.trailing, 8)
                        .padding(.top, 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? skin.previewAccent.opacity(0.7) : Color.gray.opacity(0.15), lineWidth: 1)
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(skin.displayName)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular, design: ds.fontDesign))
                        .foregroundColor(isSelected ? ds.fg : ds.fg2)
                    Text(skin.schemeLabel)
                        .font(.system(size: ds.captionSize, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background(isSelected ? ds.surface2 : ds.surface)
            .cornerRadius(ds.buttonRadius)
            .overlay(
                RoundedRectangle(cornerRadius: ds.buttonRadius)
                    .stroke(isSelected ? ds.accent.opacity(0.5) : ds.hairline,
                            lineWidth: isSelected ? 1 : 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}
