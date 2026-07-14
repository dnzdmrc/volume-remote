import SwiftUI

extension SettingsView {

    // MARK: — Behaviour

    var behaviourSection: some View {
        VStack(spacing: 14) {
            HStack {
                if ds.cuteMode {
                    Text("behaviour")
                        .font(.system(size: 14, design: .serif)).italic()
                        .foregroundColor(ds.fg2)
                } else {
                    Text("Behaviour")
                        .font(.system(size: ds.sectionTitleSize, weight: .semibold, design: ds.fontDesign))
                        .foregroundColor(ds.fg)
                }
                Spacer()
            }
            mirrorToggleCard
        }
    }

    var mirrorToggleCard: some View {
        HStack(spacing: 14) {
            ZStack {
                if ds.cuteMode {
                    Circle()
                        .fill(mirrorMode ? ds.accent.opacity(0.2) : ds.surface2)
                        .frame(width: 48, height: 48)
                        .overlay(Circle().strokeBorder(ds.fg, lineWidth: 1.5))
                } else {
                    Circle()
                        .fill(mirrorMode ? ds.accent.opacity(0.15) : ds.surface2)
                        .frame(width: 48, height: 48)
                }
                Image(systemName: mirrorMode ? "iphone.radiowaves.left.and.right" : "iphone")
                    .font(.system(size: 20, design: ds.fontDesign))
                    .foregroundColor(mirrorMode ? ds.accent : ds.fg3)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(ds.cuteMode ? "use my buttons ♡" : "Phone Buttons → Mac")
                    .font(ds.cuteMode
                          ? .system(size: 17, design: .serif).italic()
                          : .system(size: 17, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                Text(ds.cuteMode
                     ? "physical buttons mirror mac volume"
                     : "Physical volume buttons mirror to Mac")
                    .font(.system(size: ds.captionSize + 1, design: ds.fontDesign))
                    .italic(ds.cuteMode)
                    .foregroundColor(ds.fg2)
            }
            Spacer()
            if ds.cuteMode {
                Toggle("", isOn: $mirrorMode)
                    .toggleStyle(CuteToggleStyle(ink: ds.fg))
                    .labelsHidden()
                    .frame(width: 56)
            } else {
                Toggle("", isOn: $mirrorMode)
                    .labelsHidden()
                    .tint(ds.accent)
            }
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
                    .shadow(color: ds.fg.opacity(mirrorMode ? 0.14 : 0), radius: 0, x: 0, y: 3)
            } else {
                RoundedRectangle(cornerRadius: ds.buttonRadius, style: .continuous)
                    .fill(ds.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ds.buttonRadius, style: .continuous)
                            .stroke(mirrorMode ? ds.accent.opacity(0.4) : ds.hairline,
                                    lineWidth: mirrorMode ? 1 : 0.5)
                    )
            }
        }
    }
}
