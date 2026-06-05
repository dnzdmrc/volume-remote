import WidgetKit
import SwiftUI
import AppIntents

struct SmallVolumeView: View {
    let entry: VolumeEntry

    var connected: Bool { entry.connectionState == .connected }

    var body: some View {
        let theme = entry.theme
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if theme.isCute {
                    Text("volume")
                        .font(.custom("DM Serif Display", size: 11).italic())
                        .foregroundStyle(theme.fg3)
                } else {
                    Text("VOLUME")
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .foregroundStyle(theme.fg3)
                        .tracking(2)
                }
                Spacer()
                Circle()
                    .fill(connected ? theme.good : theme.fg3)
                    .frame(width: 7, height: 7)
                    .shadow(color: connected ? theme.good.opacity(0.7) : .clear, radius: 4)
            }

            Spacer()

            VStack(spacing: 4) {
                if theme.isCute {
                    Text(connected ? "\(entry.volume)" : "—")
                        .font(.custom("DM Serif Display", size: 52).italic())
                        .foregroundStyle(connected ? theme.fg : theme.fg3)
                } else {
                    Text(connected ? "\(entry.volume)" : "—")
                        .font(.system(size: 52, weight: .ultraLight, design: .rounded))
                        .foregroundStyle(connected ? theme.fg : theme.fg3)
                        .monospacedDigit()
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.surface2)
                        Capsule()
                            .fill(theme.accent)
                            .frame(width: connected ? geo.size.width * CGFloat(entry.volume) / 100 : 0)
                    }
                }
                .frame(width: 86, height: 4)
                .clipShape(Capsule())
            }
            .frame(maxWidth: .infinity)

            Spacer()

            HStack(spacing: 8) {
                Button(intent: VolumeDownIntent()) {
                    Text("−")
                        .font(.system(size: 26, weight: .light, design: .rounded))
                        .foregroundStyle(theme.fg)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.plain)
                .background(theme.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    theme.isCute
                        ? AnyView(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(theme.ink, lineWidth: 2))
                        : AnyView(EmptyView())
                )
                .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 3)

                Button(intent: VolumeUpIntent()) {
                    Text("+")
                        .font(.system(size: 24, weight: .regular, design: .rounded))
                        .foregroundStyle(connected ? theme.accentInk : theme.fg)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.plain)
                .background(connected ? theme.accent : theme.surface2,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    theme.isCute
                        ? AnyView(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(theme.ink, lineWidth: 2))
                        : AnyView(EmptyView())
                )
                .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 3)
            }
            .opacity(connected ? 1 : 0.5)
        }
        .padding(14)
        .containerBackground(for: .widget) {
            if theme.isCute {
                theme.bg
            } else {
                LinearGradient(
                    colors: [theme.bgDeep, theme.bgGradBot],
                    startPoint: .top, endPoint: .bottom
                )
            }
        }
    }
}

struct SmallVolumeWidget: Widget {
    let kind = "SmallVolumeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            SmallVolumeView(entry: entry)
        }
        .configurationDisplayName("Volume")
        .description("Control Mac volume from your Home Screen.")
        .supportedFamilies([.systemSmall])
    }
}
