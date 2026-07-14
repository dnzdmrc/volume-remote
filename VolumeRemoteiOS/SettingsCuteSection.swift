import SwiftUI

extension SettingsView {

    // MARK: — Cute Mode tweaks (shown only when cute is active)

    @ViewBuilder
    var cuteModeSection: some View {
        VStack(spacing: 18) {
            // Palette anchor
            VStack(alignment: .leading, spacing: 10) {
                Text("palette")
                    .font(.system(size: 14, design: .serif)).italic()
                    .foregroundColor(ds.fg2)
                HStack(spacing: 0) {
                    ForEach(CutePalette.allCases, id: \.rawValue) { palette in
                        CutePaletteSwatch(
                            palette: palette,
                            isSelected: ds.cutePalette == palette,
                            action: { withAnimation(ds.springAnimation) { ds.cutePalette = palette } },
                            compact: true
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
            }

            // Dial style
            VStack(alignment: .leading, spacing: 10) {
                Text("dial style")
                    .font(.system(size: 14, design: .serif)).italic()
                    .foregroundColor(ds.fg2)
                HStack(spacing: 8) {
                    ForEach(CuteDialStyle.allCases, id: \.rawValue) { style in
                        dialStyleButton(style)
                    }
                }
            }

            // Font mode + Mascot row
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("font")
                        .font(.system(size: 14, design: .serif)).italic()
                        .foregroundColor(ds.fg2)
                    HStack(spacing: 6) {
                        fontModeButton("serif", selected: ds.cuteFontSerif) {
                            withAnimation { ds.cuteFontSerif = true }
                        }
                        fontModeButton("sans", selected: !ds.cuteFontSerif) {
                            withAnimation { ds.cuteFontSerif = false }
                        }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Text("mascot")
                        .font(.system(size: 14, design: .serif)).italic()
                        .foregroundColor(ds.fg2)
                    Toggle("", isOn: Binding(
                        get: { ds.cuteMascotOn },
                        set: { v in withAnimation { ds.cuteMascotOn = v } }
                    ))
                    .toggleStyle(CuteToggleStyle(ink: ds.fg))
                    .labelsHidden()
                    .frame(width: 56)
                }
            }
        }
        .padding(16)
        .cuteCard(fill: ds.surface, ink: ds.fg)
    }

    func dialStyleButton(_ style: CuteDialStyle) -> some View {
        let selected = ds.cuteDialStyle == style
        return Button(action: {
            withAnimation(ds.springAnimation) { ds.cuteDialStyle = style }
        }) {
            HStack(spacing: 6) {
                Image(systemName: dialStyleIcon(style))
                    .font(.system(size: 13))
                Text(style.displayName)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular, design: .rounded))
            }
            .foregroundColor(selected ? ds.fg : ds.fg2)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(selected ? ds.accent : ds.surface2)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ds.fg, lineWidth: selected ? 2 : 1)
            )
            .shadow(color: ds.fg.opacity(selected ? 0.15 : 0), radius: 0, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }

    func dialStyleIcon(_ style: CuteDialStyle) -> String {
        switch style {
        case .ring:   "circle"
        case .flower: "leaf"
        case .jar:    "drop"
        }
    }

    func fontModeButton(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: selected ? .semibold : .regular,
                              design: label == "serif" ? .serif : .rounded))
                .italic(label == "serif")
                .foregroundColor(selected ? ds.fg : ds.fg2)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(selected ? ds.accent : ds.surface2)
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(ds.fg, lineWidth: selected ? 1.5 : 0.5))
        }
        .buttonStyle(.plain)
    }
}
