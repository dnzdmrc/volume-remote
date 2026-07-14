import WidgetKit
import SwiftUI
import AppIntents

struct MediumPlaybackView: View {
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
                    Text("remote")
                        .font(.custom("DM Serif Display", size: 11).italic())
                        .foregroundStyle(theme.fg3)
                } else {
                    Text("REMOTE")
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .foregroundStyle(theme.fg3)
                        .tracking(2)
                }
            }

            HStack(spacing: 6) {
                mediaButton(intent: MediaPrevIntent(),   image: "backward.fill",  accent: false,
                            height: 40, theme: theme)
                    .accessibilityLabel("Previous track")
                mediaButton(intent: MediaToggleIntent(),
                            image: entry.isPlaying ? "pause.fill" : "play.fill",
                            accent: true, height: 40, theme: theme)
                    .accessibilityLabel(entry.isPlaying ? "Pause" : "Play")
                mediaButton(intent: MediaStopIntent(),   image: "stop.fill",      accent: false,
                            height: 40, theme: theme)
                    .accessibilityLabel("Stop")
                mediaButton(intent: MediaNextIntent(),   image: "forward.fill",   accent: false,
                            height: 40, theme: theme)
                    .accessibilityLabel("Next track")
                mediaButton(intent: ToggleMuteIntent(),
                            image: entry.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                            accent: false, height: 40, theme: theme)
                    .accessibilityLabel(entry.muted ? "Unmute" : "Mute")
            }
            .opacity(connected ? 1 : 0.5)

            VStack(spacing: 6) {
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
                    Text(connected ? "\(entry.volume)" : "—")
                        .font(theme.isCute
                              ? .custom("DM Serif Display", size: 14).italic()
                              : .system(.footnote, design: .rounded).weight(.medium))
                        .foregroundStyle(theme.fg)
                        .monospacedDigit()
                }

                HStack(spacing: 8) {
                    Button(intent: VolumeDownIntent()) {
                        Text("−").font(.system(size: 20, weight: .light, design: .rounded))
                            .foregroundStyle(theme.fg).frame(width: 34, height: 28)
                    }
                    .buttonStyle(.plain)
                    .background(theme.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        theme.isCute
                            ? AnyView(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(theme.ink, lineWidth: 1.5))
                            : AnyView(EmptyView())
                    )
                    .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 2)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.surface2)
                            Capsule()
                                .fill(theme.accent)
                                .frame(width: connected ? geo.size.width * CGFloat(entry.volume) / 100 : 0)
                        }
                    }
                    .frame(height: 6)

                    Button(intent: VolumeUpIntent()) {
                        Text("+").font(.system(size: 16, weight: .light, design: .rounded))
                            .foregroundStyle(theme.fg).frame(width: 34, height: 28)
                    }
                    .buttonStyle(.plain)
                    .background(theme.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        theme.isCute
                            ? AnyView(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(theme.ink, lineWidth: 1.5))
                            : AnyView(EmptyView())
                    )
                    .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 2)
                }
                .opacity(connected ? 1 : 0.5)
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

    @ViewBuilder
    private func mediaButton<I: AppIntent>(intent: I, image: String, accent: Bool,
                                           height: CGFloat, theme: WidgetTheme) -> some View {
        Button(intent: intent) {
            Image(systemName: image)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(accent ? theme.accentInk : theme.fg)
                .frame(maxWidth: .infinity, minHeight: height)
        }
        .buttonStyle(.plain)
        .background(accent ? theme.accent : theme.surface2,
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            theme.isCute
                ? AnyView(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(theme.ink, lineWidth: 2))
                : AnyView(EmptyView())
        )
        .shadow(color: theme.isCute ? theme.ink.opacity(0.18) : .clear, radius: 0, x: 0, y: 3)
    }
}

struct MediumPlaybackWidget: Widget {
    let kind = "MediumPlaybackWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            MediumPlaybackView(entry: entry)
        }
        .configurationDisplayName("Playback")
        .description("Media controls and volume for your Mac.")
        .supportedFamilies([.systemMedium])
    }
}
