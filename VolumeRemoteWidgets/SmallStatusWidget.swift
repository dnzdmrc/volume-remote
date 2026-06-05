import WidgetKit
import SwiftUI

struct SmallStatusView: View {
    let entry: VolumeEntry

    var connected: Bool { entry.connectionState == .connected }

    private var statusLabel: String {
        switch entry.connectionState {
        case .connected:    return "CONNECTED"
        case .connecting:   return "CONNECTING"
        case .disconnected: return "OFFLINE"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(statusLabel)
                    .font(.system(.caption2, design: .monospaced).weight(.medium))
                    .foregroundStyle(WDS.fg3)
                    .tracking(2)
                Spacer()
                Circle()
                    .fill(connected ? WDS.good : WDS.fg3)
                    .frame(width: 7, height: 7)
                    .shadow(color: connected ? WDS.good.opacity(0.7) : .clear, radius: 4)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: connected ? "wifi" : "wifi.slash")
                    .font(.system(size: 26))
                    .foregroundStyle(connected ? WDS.accent : WDS.fg3)

                Text(entry.deviceName)
                    .font(.system(.headline, weight: .semibold))
                    .foregroundStyle(connected ? WDS.fg : WDS.fg3)
                    .lineLimit(1)

                Text(connected ? "via Wi-Fi · LAN" : "Open app to connect")
                    .font(.caption2)
                    .foregroundStyle(WDS.fg3)
            }

            Spacer()

            Divider().overlay(WDS.veryFaint)
                .padding(.bottom, 6)

            HStack {
                Text(connected ? "Vol \(entry.volume)\(entry.muted ? " · Muted" : "")" : "—")
                    .font(.system(.caption2, weight: .medium))
                    .foregroundStyle(WDS.fg2)
                Spacer()
                Text(relativeTime)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(WDS.fg3)
            }
        }
        .padding(14)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [WDS.bgDeep, WDS.bgDeeperBlack],
                startPoint: .top, endPoint: .bottom
            )
        }
    }

    private var relativeTime: String {
        let diff = Date().timeIntervalSince(entry.date)
        if diff < 60 { return "now" }
        let mins = Int(diff / 60)
        return "\(mins)m ago"
    }
}

struct SmallStatusWidget: Widget {
    let kind = "SmallStatusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VolumeStateProvider()) { entry in
            SmallStatusView(entry: entry)
        }
        .configurationDisplayName("Connection")
        .description("Shows Mac connection status.")
        .supportedFamilies([.systemSmall])
    }
}
