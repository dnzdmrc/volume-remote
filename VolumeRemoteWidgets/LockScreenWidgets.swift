import WidgetKit
import SwiftUI
import AppIntents

// MARK: — Circular volume gauge

struct LockCircularVolumeView: View {
    let entry: VolumeEntry

    var body: some View {
        ZStack {
            if entry.connectionState == .connected && !entry.muted {
                Gauge(value: Double(entry.volume), in: 0...100) {
                    EmptyView()
                } currentValueLabel: {
                    Text("\(entry.volume)")
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .minimumScaleFactor(0.6)
                        .widgetAccentable()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(WDS.accent)
            } else if entry.muted {
                Gauge(value: 0, in: 0...100) {
                    EmptyView()
                } currentValueLabel: {
                    Image(systemName: "speaker.slash.fill")
                        .widgetAccentable()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(WDS.fg3)
            } else {
                Gauge(value: 0, in: 0...100) {
                    EmptyView()
                } currentValueLabel: {
                    Image(systemName: "antenna.radiowaves.left.and.right.slash")
                        .font(.caption2)
                        .foregroundStyle(WDS.fg3)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(WDS.fg3)
            }
        }
        .containerBackground(.clear, for: .widget)
    }
}

struct LockCircularVolumeWidget: Widget {
    let kind = "LockCircularVolumeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            LockCircularVolumeView(entry: entry)
        }
        .configurationDisplayName("Volume")
        .description("Current Mac volume at a glance.")
        .supportedFamilies([.accessoryCircular])
    }
}

// MARK: — Rectangular volume widget · v2 spec (3-cell layout)

struct LockRectangularVolumeView: View {
    let entry: VolumeEntry

    var connected: Bool { entry.connectionState == .connected }
    var cute: Bool { entry.cuteMode }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                if cute {
                    Text(connected ? (entry.muted ? "muted" : "volume") : "disconnected")
                        .font(.custom("DM Serif Display", size: 11).italic())
                        .foregroundStyle(.secondary)
                } else {
                    Text(connected ? (entry.muted ? "MUTED" : "VOLUME") : "DISCONNECTED")
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .tracking(1.5)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if connected {
                    Text("\(entry.volume)")
                        .font(cute
                              ? .custom("DM Serif Display", size: 13).italic()
                              : .system(.caption, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .widgetAccentable()
                }
            }

            // 3-cell row: − · × · +
            HStack(spacing: 4) {
                lockCell(intent: VolumeDownIntent(), glyph: "minus",  primary: false, cute: cute)
                lockCell(intent: ToggleMuteIntent(),
                         glyph: entry.muted ? "speaker.slash.fill" : "speaker.fill",
                         primary: false, cute: cute)
                lockCell(intent: VolumeUpIntent(),   glyph: "plus",   primary: true,  cute: cute)
            }
            .frame(height: 28)
            .opacity(connected ? 1 : 0.4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.clear, for: .widget)
    }
}

// MARK: — Rectangular playback widget · v2 spec (2-cell layout)

struct LockRectangularPlaybackView: View {
    let entry: VolumeEntry

    var connected: Bool { entry.connectionState == .connected }
    var cute: Bool { entry.cuteMode }

    var stateText: String {
        guard connected else { return cute ? "disconnected" : "DISCONNECTED" }
        if cute { return entry.isPlaying ? "playing" : "paused" }
        return entry.isPlaying ? "PLAYING" : "PAUSED"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                if cute {
                    Text("media")
                        .font(.custom("DM Serif Display", size: 11).italic())
                        .foregroundStyle(.secondary)
                } else {
                    Text("MEDIA")
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .tracking(1.5)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if cute {
                    Text(stateText)
                        .font(.custom("DM Serif Display", size: 11).italic())
                        .foregroundStyle(.secondary)
                } else {
                    Text(stateText)
                        .font(.system(.caption2, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            // 2-cell row: ▶/⏸ · ■
            HStack(spacing: 4) {
                lockCell(intent: MediaToggleIntent(),
                         glyph: entry.isPlaying ? "pause.fill" : "play.fill",
                         primary: true, cute: cute)
                lockCell(intent: MediaStopIntent(), glyph: "stop.fill",
                         primary: false, cute: cute)
            }
            .frame(height: 28)
            .opacity(connected ? 1 : 0.4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.clear, for: .widget)
    }
}

// MARK: — Shared lock-screen cell helper

@ViewBuilder
private func lockCell<I: AppIntent>(
    intent: I, glyph: String, primary: Bool, cute: Bool
) -> some View {
    let cellRadius: CGFloat = cute ? 9 : 7
    let bgOpacity:  Double  = primary ? 0.34 : 0.14
    let ringOpacity: Double = primary ? 0.65 : (cute ? 0.32 : 0.18)
    let glyphWeight: Font.Weight = cute ? .medium : .regular

    Button(intent: intent) {
        Image(systemName: glyph)
            .font(.system(size: 13, weight: glyphWeight))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .widgetAccentable()
    }
    .buttonStyle(.plain)
    .background(
        RoundedRectangle(cornerRadius: cellRadius, style: .continuous)
            .fill(Color.white.opacity(bgOpacity))
            .overlay(
                RoundedRectangle(cornerRadius: cellRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(ringOpacity), lineWidth: 1)
            )
    )
}

struct LockRectangularVolumeWidget: Widget {
    let kind = "LockRectangularVolumeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            LockRectangularVolumeView(entry: entry)
        }
        .configurationDisplayName("Volume Controls")
        .description("Volume level, bar, and +/−/mute buttons.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct LockRectangularPlaybackWidget: Widget {
    let kind = "LockRectangularPlaybackWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            LockRectangularPlaybackView(entry: entry)
        }
        .configurationDisplayName("Media Controls")
        .description("Rewind, play/pause, skip and stop on the lock screen.")
        .supportedFamilies([.accessoryRectangular])
    }
}

// MARK: — Inline volume label

struct LockInlineVolumeView: View {
    let entry: VolumeEntry

    var body: some View {
        if entry.connectionState != .connected {
            Label("Not connected", systemImage: "antenna.radiowaves.left.and.right.slash")
        } else if entry.muted {
            Label("Muted", systemImage: "speaker.slash.fill")
        } else {
            Label("Vol \(entry.volume)", systemImage: "speaker.wave.2.fill")
        }
    }
}

struct LockInlineVolumeWidget: Widget {
    let kind = "LockInlineVolumeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            LockInlineVolumeView(entry: entry)
        }
        .configurationDisplayName("Volume (Inline)")
        .description("Volume level in the lock screen clock area.")
        .supportedFamilies([.accessoryInline])
    }
}
