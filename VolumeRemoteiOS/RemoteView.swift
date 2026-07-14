import SwiftUI
import VolumeRemoteViewModel

struct ErrorBannerView: View {
    @Environment(AppTheme.self) var ds
    let banner: ErrorBanner
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: banner.severity == .blocking ? "lock.fill" : "exclamationmark.circle.fill")
                .foregroundColor(banner.severity == .blocking ? ds.danger : ds.accent)
                .font(.system(size: 14, design: ds.fontDesign))
            VStack(alignment: .leading, spacing: 2) {
                Text(banner.title)
                    .font(.system(size: 13, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                if !banner.detail.isEmpty {
                    Text(banner.detail)
                        .font(.system(size: ds.captionSize + 1, design: ds.fontDesign))
                        .foregroundColor(ds.fg2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if banner.severity == .blocking {
                Button("OK", action: onDismiss)
                    .font(.system(size: 12, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.danger)
            }
        }
        .padding(12)
        .background(ds.backgroundSoft.opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: ds.buttonRadius))
        .overlay(RoundedRectangle(cornerRadius: ds.buttonRadius)
            .stroke(banner.severity == .blocking ? ds.danger.opacity(0.4) : ds.accent.opacity(0.25), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { if banner.severity == .transient { onDismiss() } }
    }
}

struct RemoteView: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: RemoteViewModel
    @Binding var mirrorMode: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: ds.sectionSpacing) {
                headerRow
                volumeSection
                playbackSection
                appsSection
                powerSection
                Spacer(minLength: 20)
            }
        }
        .background(ds.background)
        .overlay(alignment: .top) {
            if let banner = vm.errorBanner {
                ErrorBannerView(banner: banner) { vm.errorBanner = nil }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .transition(ds.cuteMode
                        ? .asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                                .animation(.easeOut(duration: 0.12))
                          )
                        : .move(edge: .top).combined(with: .opacity)
                    )
            }
        }
        .animation(
            ds.cuteMode
                ? .spring(response: 0.4, dampingFraction: 0.7)
                : .easeInOut(duration: 0.25),
            value: vm.errorBanner
        )
    }

    // MARK: — Header

    private var headerRow: some View {
        HStack {
            if ds.cuteMode {
                VStack(alignment: .leading, spacing: 2) {
                    Text("volume remote")
                        .font(.system(size: ds.sectionTitleSize, design: .serif).italic())
                        .foregroundColor(ds.fg)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(vm.connectionOK ? ds.good : ds.danger)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().stroke(ds.fg.opacity(0.2), lineWidth: 1))
                            .accessibilityHidden(true)
                        Text(vm.connectionOK ? "connected to your mac ♡" : "looking for your mac…")
                            .font(.system(size: 12, design: .serif).italic())
                            .foregroundColor(ds.fg2)
                        if !vm.connectionOK {
                            Button(action: { vm.onReconnect?() }) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(ds.fg3)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Reconnect to Mac")
                        }
                    }
                }
                Spacer()
                if ds.cuteMascotOn {
                    MascotView(
                        size: 32,
                        mood: vm.connectionOK ? .happy : .idle,
                        bodyColor: ds.cutePalette.accent,
                        inkColor: ds.cutePalette.ink
                    )
                }
            } else {
                Text("Volume Remote")
                    .font(.system(size: ds.sectionTitleSize, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                Spacer()
                HStack(spacing: 8) {
                    if !vm.connectionOK {
                        Button(action: { vm.onReconnect?() }) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .medium, design: ds.fontDesign))
                                .foregroundColor(ds.fg3)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Reconnect to Mac")
                    }
                    Circle()
                        .fill(vm.connectionOK ? ds.good : ds.danger)
                        .frame(width: 8, height: 8)
                        .shadow(color: vm.connectionOK ? ds.good.opacity(0.6) : ds.danger.opacity(0.6), radius: 4)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    // MARK: — Volume section

    private var volumeSection: some View {
        VStack(spacing: 16) {
            sectionHeader("volume")

            HStack(spacing: 20) {
                volumeAdjustButton(up: false)
                    .accessibilityLabel("Decrease volume")
                    .accessibilityHint("Hold to ramp continuously")
                VStack(spacing: 12) {
                    VolumeRing(volume: vm.volume, muted: vm.muted)
                    muteButton
                }
                volumeAdjustButton(up: true)
                    .accessibilityLabel("Increase volume")
                    .accessibilityHint("Hold to ramp continuously")
            }
            .padding(.top, 8)

            mirrorToggleRow
        }
        .padding(.horizontal, 20)
    }

    private var mirrorToggleRow: some View {
        HStack(spacing: 10) {
            Image(systemName: mirrorMode ? "iphone.radiowaves.left.and.right" : "iphone")
                .font(.system(size: 15, design: ds.fontDesign))
                .foregroundColor(mirrorMode ? ds.accent : ds.fg3)
            VStack(alignment: .leading, spacing: 2) {
                Text(ds.cuteMode ? "use my buttons ♡" : "Phone Buttons → Mac")
                    .font(ds.cuteMode
                          ? .system(size: ds.bodySize, design: .serif).italic()
                          : .system(size: ds.bodySize, weight: .medium, design: ds.fontDesign))
                    .foregroundColor(mirrorMode ? ds.accent : ds.fg)
                Text(mirrorMode
                     ? (ds.cuteMode ? "physical buttons control mac volume" : "Physical buttons mirror to Mac")
                     : (ds.cuteMode ? "tap to let your buttons control mac" : "Tap to mirror volume to Mac"))
                    .font(.system(size: ds.labelSize, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
            }
            Spacer()
            if ds.cuteMode {
                Toggle("", isOn: $mirrorMode)
                    .toggleStyle(CuteToggleStyle(ink: ds.fg))
                    .labelsHidden()
                    .frame(width: 56)
                    .disabled(!vm.connectionOK)
            } else {
                Toggle("", isOn: $mirrorMode)
                    .labelsHidden()
                    .tint(ds.accent)
                    .disabled(!vm.connectionOK)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: ds.largeButtonHeight)
        .padding(.horizontal, 14)
        .background(ds.surface)
        .cornerRadius(ds.buttonRadius)
        .overlay(
            RoundedRectangle(cornerRadius: ds.buttonRadius)
                .stroke(
                    mirrorMode
                        ? ds.accent.opacity(ds.cuteMode ? 1.0 : 0.4)
                        : (ds.cuteMode ? ds.fg : ds.hairline),
                    lineWidth: ds.cuteMode ? 2 : 0.5
                )
        )
        .shadow(color: ds.cuteMode && mirrorMode ? ds.accent.opacity(0.18) : .clear,
                radius: 0, x: 0, y: 3)
        .opacity(vm.connectionOK ? 1.0 : 0.45)
        .accessibilityLabel("Phone buttons mirror to Mac")
        .accessibilityValue(mirrorMode ? "On" : "Off")
    }

    @ViewBuilder
    private func volumeAdjustButton(up: Bool) -> some View {
        let symbol = up ? "plus" : "minus"

        if ds.cuteMode {
            let fill = up ? ds.cuteLavender : ds.surface
            HoldButton(
                onBegin: { vm.beginHoldVolume(up: up) },
                onEnd:   { vm.endHoldVolume() }
            ) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundColor(ds.fg)
                    .frame(width: 52, height: 52)
                    .background(
                        Circle()
                            .fill(fill)
                            .overlay(Circle().strokeBorder(ds.fg, lineWidth: 2))
                    )
                    .shadow(color: ds.fg.opacity(0.18), radius: 0, x: 0, y: 3)
            }
        } else {
            HoldButton(
                onBegin: { vm.beginHoldVolume(up: up) },
                onEnd:   { vm.endHoldVolume() }
            ) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                    .frame(width: 48, height: 48)
                    .background(ds.surface)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(ds.hairline, lineWidth: 0.5))
            }
        }
    }

    private var muteButton: some View {
        Group {
            if ds.cuteMode {
                Button(action: { vm.toggleMute() }) {
                    Image(systemName: vm.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 16, design: .rounded))
                        .foregroundColor(vm.muted ? ds.danger : ds.fg2)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(StickerButtonStyle(
                    fill: vm.muted ? ds.danger.opacity(0.18) : ds.surface,
                    ink: ds.fg, radius: 999
                ))
            } else {
                Button(action: { vm.toggleMute() }) {
                    ZStack {
                        Circle()
                            .fill(vm.muted ? ds.danger.opacity(0.18) : ds.surface)
                            .frame(width: 40, height: 40)
                            .overlay(Circle().stroke(ds.hairline, lineWidth: 0.5))
                        Image(systemName: vm.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 16, design: ds.fontDesign))
                            .foregroundColor(vm.muted ? ds.danger : ds.fg2)
                    }
                }
            }
        }
        .accessibilityLabel(vm.muted ? "Unmute" : "Mute")
        .accessibilityValue(vm.muted ? "Muted" : "Not muted")
    }

    // MARK: — Playback section

    private var playbackSection: some View {
        VStack(spacing: 14) {
            sectionHeader("playback")
            MediaControlRow(vm: vm)
            playPauseHintButton
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private var playPauseHintButton: some View {
        if ds.cuteMode {
            Button(action: { vm.mediaTogglePlayPause() }) {
                HStack(spacing: 10) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 14))
                        .foregroundColor(ds.fg3)
                    Text("play / pause")
                        .font(.system(size: ds.bodySize, design: .serif).italic())
                        .foregroundColor(ds.fg)
                    Text("Space")
                        .font(.system(size: 12, design: .monospaced).weight(.semibold))
                        .foregroundColor(ds.fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(ds.cuteButter)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(ds.fg, lineWidth: 1.5)
                        )
                        .shadow(color: ds.fg.opacity(0.14), radius: 0, x: 0, y: 1.5)
                }
                .frame(maxWidth: .infinity)
                .frame(height: ds.buttonHeight)
                .foregroundColor(ds.fg)
            }
            .buttonStyle(StickerButtonStyle(fill: ds.surface, ink: ds.fg, radius: ds.buttonRadius))
        } else {
            Button(action: { vm.mediaTogglePlayPause() }) {
                HStack(spacing: 10) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 14, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                    Text("Play / Pause")
                        .font(.system(size: ds.bodySize, weight: .medium, design: ds.fontDesign))
                        .foregroundColor(ds.fg)
                    Text("Space")
                        .font(.system(size: 12, weight: .regular, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(ds.surface2)
                        .cornerRadius(ds.chipRadius / 2)
                }
                .frame(maxWidth: .infinity)
                .frame(height: ds.buttonHeight)
                .background(ds.surface)
                .cornerRadius(ds.buttonRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: ds.buttonRadius)
                        .stroke(ds.hairline, lineWidth: 0.5)
                )
            }
        }
    }

    // MARK: — Apps section

    private var appsSection: some View {
        VStack(spacing: 14) {
            AppChipsGrid(vm: vm)
        }
        .padding(.horizontal, 20)
    }

    // MARK: — Power section

    private var powerSection: some View {
        VStack(spacing: 14) {
            sectionHeader("power")
            wakeButton
        }
        .padding(.horizontal, 20)
    }

    private var wakeButton: some View {
        let connected = vm.connectionOK
        let hasMac    = vm.storedMACAddress != nil
        let disabled  = !connected && !hasMac

        return Button(action: {
            if connected {
                vm.wakeDisplay()
            } else if let mac = vm.storedMACAddress {
                Task { WakeOnLAN.send(macAddress: mac) }
            }
        }) {
            HStack(spacing: 10) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 16, design: ds.fontDesign))
                    .foregroundColor(disabled ? ds.fg3 : ds.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ds.cuteMode ? "wake mac ♡" : "Wake Mac")
                        .font(ds.cuteMode
                              ? .system(size: ds.bodySize, design: .serif).italic()
                              : .system(size: ds.bodySize, weight: .medium, design: ds.fontDesign))
                        .foregroundColor(disabled ? ds.fg3 : ds.fg)
                    Text(connected
                         ? (ds.cuteMode ? "wakes the display via remote" : "Wakes display via remote")
                         : hasMac
                             ? "Sends Wake-on-LAN · requires Wi-Fi sleep enabled"
                             : "Connect once to enable Wake-on-LAN")
                        .font(.system(size: ds.labelSize, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .frame(height: ds.largeButtonHeight)
            .padding(.horizontal, 14)
            .background(ds.surface)
            .cornerRadius(ds.buttonRadius)
            .overlay(
                RoundedRectangle(cornerRadius: ds.buttonRadius)
                    .stroke(ds.cuteMode ? ds.fg : ds.hairline,
                            lineWidth: ds.cuteMode ? 2 : 0.5)
            )
            .shadow(color: ds.cuteMode && !disabled ? ds.fg.opacity(0.14) : .clear,
                    radius: 0, x: 0, y: 3)
        }
        .disabled(disabled)
    }

    // MARK: — Section header

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            if ds.cuteMode {
                CuteSectionLabel(text: title, color: ds.fg3)
            } else {
                Text(title)
                    .font(.system(size: ds.labelSize, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
                    .textCase(.uppercase)
                    .kerning(1.1)
                Spacer()
            }
        }
    }
}
