import WidgetKit
import SwiftUI
import AppIntents

struct MediumVolumeView: View {
    let entry: VolumeEntry

    var connected: Bool { entry.connectionState == .connected }

    var body: some View {
        let theme = entry.theme
        VStack(spacing: 10) {
            HStack {
                Circle()
                    .fill(connected ? theme.good : theme.fg3)
                    .frame(width: 7, height: 7)
                    .shadow(color: connected ? theme.good.opacity(0.7) : .clear, radius: 4)
                    .accessibilityHidden(true)
                Text(connected ? entry.deviceName : "Not connected")
                    .font(theme.isCute
                          ? .system(.footnote, design: .monospaced)
                          : .system(.footnote, weight: .medium))
                    .foregroundStyle(theme.fg)
                Spacer()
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
            }

            HStack(spacing: 12) {
                Button(intent: VolumeDownIntent()) {
                    Text("−")
                        .font(.system(size: 34, weight: .light, design: .rounded))
                        .foregroundStyle(theme.fg)
                        .frame(width: 54, height: 52)
                }
                .accessibilityLabel("Volume down")
                .buttonStyle(.plain)
                .background(theme.surface2, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(
                    theme.isCute
                        ? AnyView(RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(theme.ink, lineWidth: 2))
                        : AnyView(EmptyView())
                )
                .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 3)

                // Center number tile
                ZStack(alignment: .leading) {
                    if theme.isCute {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .fill(theme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 17, style: .continuous)
                                    .strokeBorder(theme.ink, lineWidth: 2)
                            )
                        Text(connected ? "\(entry.volume)" : "—")
                            .font(.custom("DM Serif Display", size: 30).italic())
                            .foregroundStyle(connected ? theme.fg : theme.fg3)
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        RoundedRectangle(cornerRadius: 17)
                            .fill(theme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 17)
                                    .strokeBorder(theme.hairline, lineWidth: 0.5)
                            )
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 17)
                                .fill(LinearGradient(
                                    colors: [theme.accentDeep.opacity(0.33), theme.accent.opacity(0.20)],
                                    startPoint: .leading, endPoint: .trailing
                                ))
                                .frame(width: connected ? geo.size.width * CGFloat(entry.volume) / 100 : 0)
                        }
                        Text(connected ? "\(entry.volume)" : "—")
                            .font(.system(size: 30, weight: .light, design: .rounded))
                            .foregroundStyle(theme.fg)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .frame(height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 3)

                Button(intent: VolumeUpIntent()) {
                    Text("+")
                        .font(.system(size: 30, weight: .regular, design: .rounded))
                        .foregroundStyle(connected ? theme.accentInk : theme.fg)
                        .frame(width: 54, height: 52)
                }
                .accessibilityLabel("Volume up")
                .buttonStyle(.plain)
                .background(connected ? theme.accent : theme.surface2,
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(
                    theme.isCute
                        ? AnyView(RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(theme.ink, lineWidth: 2))
                        : AnyView(EmptyView())
                )
                .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 3)
            }
            .opacity(connected ? 1 : 0.5)

            HStack {
                Button(intent: ToggleMuteIntent()) {
                    HStack(spacing: 6) {
                        Image(systemName: entry.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(entry.muted ? theme.danger : theme.fg3)
                        Text(entry.muted ? "Unmute" : "Mute")
                            .font(.system(.caption2, weight: .medium))
                            .foregroundStyle(theme.fg3)
                    }
                }
                .buttonStyle(.plain)
                .opacity(connected ? 1 : 0.5)

                Spacer()
                if theme.isCute {
                    Text("remote")
                        .font(.custom("DM Serif Display", size: 11).italic())
                        .foregroundStyle(theme.fg3.opacity(0.5))
                } else {
                    Text("REMOTE")
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .foregroundStyle(theme.fg3.opacity(0.5))
                        .tracking(2)
                }
            }
        }
        .padding(18)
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

struct MediumVolumeWidget: Widget {
    let kind = "MediumVolumeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            MediumVolumeView(entry: entry)
        }
        .configurationDisplayName("Volume Control")
        .description("Adjust Mac volume from your Home Screen.")
        .supportedFamilies([.systemMedium])
    }
}
