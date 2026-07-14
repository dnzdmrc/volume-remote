import SwiftUI
import VolumeRemoteShared

extension SettingsView {

    // MARK: — Diagnostics

    var diagnosticsHeader: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Diagnostics")
                    .font(.system(size: ds.sectionTitleSize, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                Spacer()
            }
            HStack {
                Text("System metrics only. No user data collected.")
                    .font(.system(size: ds.captionSize + 1, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
                Spacer()
            }
        }
    }

    var collectButton: some View {
        Group {
            if ds.cuteMode {
                Button {
                    vm.collect()
                } label: {
                    HStack(spacing: 8) {
                        if vm.state == .loading {
                            ProgressView().tint(ds.accentInk).scaleEffect(0.85)
                        }
                        Text(vm.state == .loading ? "collecting…" : "collect stats ♡")
                            .font(.system(size: 16, design: .serif)).italic()
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: ds.buttonHeight)
                    .foregroundColor(ds.fg)
                }
                .buttonStyle(StickerButtonStyle(fill: ds.accent, ink: ds.fg, radius: ds.buttonRadius))
                .disabled(vm.state == .loading)
            } else {
                Button {
                    vm.collect()
                } label: {
                    HStack(spacing: 8) {
                        if vm.state == .loading {
                            ProgressView().tint(ds.accentInk).scaleEffect(0.85)
                        }
                        Text(vm.state == .loading ? "Collecting…" : "Collect Stats")
                            .font(.system(size: 16, weight: .semibold, design: ds.fontDesign))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: ds.buttonHeight)
                    .background(ds.accent)
                    .foregroundColor(ds.accentInk)
                    .clipShape(RoundedRectangle(cornerRadius: ds.cardRadius))
                }
                .disabled(vm.state == .loading)
            }
        }
    }

    @ViewBuilder
    var iosCard: some View {
        DiagCard(title: "iPhone") {
            if let s = vm.iosSnapshot {
                row("Model", s.iosDeviceModel)
                row("iOS", s.iosSystemVersion)
                row("App RAM", "\(s.iosAppMemoryMB) MB")
                row("Device RAM", "\(s.iosPhysicalMemoryMB) MB")
                row("Battery", batteryString(s))
                row("Low power", s.iosLowPowerMode ? "ON" : "off")
                row("Thermal", s.iosThermalState.rawValue)
                row("Cores", "\(s.iosProcessorCount)")
                row("Uptime", formatUptime(s.iosUptimeSeconds))
                Divider().background(ds.hairline).padding(.vertical, 2)
                Text("at \(formatTime(s.iosCollectedAt))")
                    .font(.system(size: ds.captionSize, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
            } else {
                Text("—").font(.caption).foregroundColor(ds.fg3)
            }
        }
    }

    @ViewBuilder
    var macCard: some View {
        DiagCard(title: "Mac") {
            if let s = vm.macSnapshot {
                row("Model", s.macModel)
                row("macOS", s.macSystemVersion)
                row("App RAM", "\(s.macAppMemoryMB) MB")
                row("App CPU", String(format: "%.1f%%", s.macAppCPUPercent))
                row("Device RAM", "\(s.macPhysicalMemoryMB) MB")
                row("Thermal", s.macThermalState.rawValue)
                row("Cores", "\(s.macProcessorCount)")
                row("App uptime", formatUptime(s.macAppUptimeSeconds))
                row("Sys uptime", formatUptime(s.macUptimeSeconds))
                row("Peers", "\(s.macConnectedPeerCount)")
                Divider().background(ds.hairline).padding(.vertical, 2)
                Text("at \(formatTime(s.macCollectedAt))")
                    .font(.system(size: ds.captionSize, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
            } else if case .failed = vm.state {
                Text("Not connected")
                    .font(.caption)
                    .foregroundColor(ds.fg3)
            } else if vm.state == .loading {
                ProgressView().tint(ds.fg3).scaleEffect(0.7)
            } else {
                Text("—").font(.caption).foregroundColor(ds.fg3)
            }
        }
    }

    @ViewBuilder
    func row(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(key)
                .font(.system(size: ds.captionSize + 2, design: ds.fontDesign))
                .foregroundColor(ds.fg2)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: ds.captionSize + 1, weight: .medium, design: .monospaced))
                .foregroundColor(ds.fg)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    func batteryString(_ s: IOSDiagnosticsReport) -> String {
        guard s.iosBatteryLevel >= 0 else { return "—" }
        return "\(Int(s.iosBatteryLevel * 100))% \(s.iosBatteryState.rawValue)"
    }

    func formatUptime(_ seconds: Double) -> String {
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }

    private static let _timeFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f
    }()

    func formatTime(_ date: Date) -> String {
        Self._timeFmt.string(from: date)
    }
}

// MARK: — DiagCard

private struct DiagCard<Content: View>: View {
    @Environment(AppTheme.self) var ds
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: ds.fontDesign))
                .foregroundColor(ds.fg)
            Divider().background(ds.hairline)
            VStack(alignment: .leading, spacing: 5) { content }
        }
        .padding(ds.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.surface)
        .clipShape(RoundedRectangle(cornerRadius: ds.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: ds.cardRadius).stroke(ds.hairline, lineWidth: 0.5))
    }
}
