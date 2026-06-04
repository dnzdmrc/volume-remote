import SwiftUI
import VolumeRemoteShared

struct SettingsView: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: SettingsViewModel
    @Binding var mirrorMode: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if ds.cuteMode {
                    cuteModeSection
                    Divider()
                        .background(ds.hairline)
                        .padding(.vertical, 4)
                }

                appearanceSection
                Divider()
                    .background(ds.hairline)
                    .padding(.vertical, 4)
                behaviourSection
                Divider()
                    .background(ds.hairline)
                    .padding(.vertical, 4)
                diagnosticsHeader
                collectButton
                if vm.iosSnapshot != nil || vm.macSnapshot != nil {
                    HStack(alignment: .top, spacing: 12) {
                        iosCard
                        macCard
                    }
                }
                if case .failed(let msg) = vm.state {
                    Text(msg)
                        .font(.system(size: ds.captionSize + 1, design: ds.fontDesign))
                        .foregroundColor(ds.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4)
                }
                Spacer(minLength: 40)
            }
            .padding(20)
        }
        .background(ds.background.ignoresSafeArea())
        .preferredColorScheme(ds.colorScheme)
    }

    // MARK: — Cute Mode tweaks (shown only when cute is active)

    @ViewBuilder
    private var cuteModeSection: some View {
        VStack(spacing: 18) {
            // Palette anchor
            VStack(alignment: .leading, spacing: 10) {
                Text("palette")
                    .font(.system(size: 14, design: .serif)).italic()
                    .foregroundColor(ds.fg2)
                HStack(spacing: 0) {
                    ForEach(CutePalette.allCases, id: \.rawValue) { palette in
                        // TODO: replace with CuteComponents CutePaletteSwatch (Phase F)
                        Button {
                            withAnimation(ds.springAnimation) { ds.cutePalette = palette }
                        } label: {
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle().strokeBorder(
                                        ds.cutePalette == palette ? ds.fg : Color.clear,
                                        lineWidth: 2
                                    )
                                )
                        }
                        .buttonStyle(.plain)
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
                // Font mode toggle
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
                // Mascot toggle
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
        // TODO: replace with .cuteCard(fill:ink:radius:) from CuteComponents (Phase F)
        .padding(16)
        .background(ds.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func dialStyleButton(_ style: CuteDialStyle) -> some View {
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

    private func dialStyleIcon(_ style: CuteDialStyle) -> String {
        switch style {
        case .ring:   "circle"
        case .flower: "leaf"
        case .jar:    "drop"
        }
    }

    private func fontModeButton(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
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

    // MARK: — Behaviour

    private var behaviourSection: some View {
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

    // TODO: C3 PhoneVolumeMonitor will observe vm.mirrorMode and start/stop monitoring
    private var mirrorToggleCard: some View {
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

    // MARK: — Appearance (skin picker + cute toggle)

    private var appearanceSection: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Appearance")
                    .font(.system(size: ds.sectionTitleSize, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                Spacer()
            }

            // Cute mode toggle card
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

    private var cuteModeToggleCard: some View {
        Button(action: {
            withAnimation(ds.springAnimation) { ds.cuteMode.toggle() }
        }) {
            HStack(spacing: 14) {
                if ds.cuteMode {
                    // TODO: replace with MascotView from CuteComponents (Phase F)
                    Text("✿")
                        .font(.system(size: 48))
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

    private func skinCard(_ skin: Skin) -> some View {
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

    // MARK: — Diagnostics

    private var diagnosticsHeader: some View {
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

    private var collectButton: some View {
        // TODO: replace cute branch with StickerButtonStyle from CuteComponents (Phase F)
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
                    .background(ds.accent)
                    .foregroundColor(ds.fg)
                    .clipShape(RoundedRectangle(cornerRadius: ds.buttonRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: ds.buttonRadius)
                            .strokeBorder(ds.fg, lineWidth: 2)
                    )
                }
                .buttonStyle(.plain)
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
    private var iosCard: some View {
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
    private var macCard: some View {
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
    private func row(_ key: String, _ value: String) -> some View {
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

    private func batteryString(_ s: IOSDiagnosticsReport) -> String {
        guard s.iosBatteryLevel >= 0 else { return "—" }
        return "\(Int(s.iosBatteryLevel * 100))% \(s.iosBatteryState.rawValue)"
    }

    private func formatUptime(_ seconds: Double) -> String {
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }

    private static let _timeFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f
    }()

    private func formatTime(_ date: Date) -> String {
        Self._timeFmt.string(from: date)
    }
}

// MARK: — Cute toggle style

struct CuteToggleStyle: ToggleStyle {
    var ink: Color

    func makeBody(configuration: Configuration) -> some View {
        Button(action: { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            configuration.isOn = !configuration.isOn
        }}) {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? Color(hex: "D88AA1") : Color(hex: "F5EBD2"))
                    .overlay(Capsule().strokeBorder(ink, lineWidth: 1.5))
                    .frame(width: 52, height: 30)
                    .shadow(color: ink.opacity(0.12), radius: 0, x: 0, y: 2)
                Circle()
                    .fill(.white)
                    .overlay(Circle().strokeBorder(ink, lineWidth: 1.5))
                    .frame(width: 22, height: 22)
                    .padding(3)
            }
        }
        .buttonStyle(.plain)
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
