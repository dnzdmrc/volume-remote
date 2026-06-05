import SwiftUI
import VolumeRemoteViewModel

struct ErrorBanner: Identifiable, Equatable {
    enum Severity { case transient, blocking }
    let id = UUID()
    let title: String
    let detail: String
    let severity: Severity
    static func == (lhs: ErrorBanner, rhs: ErrorBanner) -> Bool { lhs.id == rhs.id }
}

func mapToErrorBanner(_ error: Error) -> ErrorBanner? {
    if let rce = error as? RemoteControllerError {
        switch rce {
        case .disconnected: return nil
        case .serverError(let msg) where msg.contains("accessibilityDenied"):
            return ErrorBanner(title: "Accessibility required",
                               detail: "Grant access on the Mac: System Settings → Privacy & Security → Accessibility.",
                               severity: .blocking)
        case .serverError(let msg):
            return ErrorBanner(title: "Mac error", detail: msg, severity: .transient)
        case .unexpectedResponse:
            return ErrorBanner(title: "Unexpected response", detail: "Try again.", severity: .transient)
        case .timedOut:
            return ErrorBanner(title: "No response", detail: "Mac didn't respond in time.", severity: .transient)
        default:
            break
        }
    }
    return ErrorBanner(title: "Couldn't reach Mac", detail: "", severity: .transient)
}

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
    @ObservedObject var vm: RemoteViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                headerRow
                volumeSection
                playbackSection
                Spacer(minLength: 20)
            }
        }
        .background(DesignTokens.appBackground)
        .alert("Error", isPresented: Binding(
            get: { vm.lastError != nil },
            set: { if !$0 { vm.lastError = nil } }
        )) {
            Button("OK") { vm.lastError = nil }
        } message: {
            Text(vm.lastError ?? "")
        }
    }

    private var headerRow: some View {
        HStack {
            Text("Volume Remote")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
            Spacer()
            HStack(spacing: 8) {
                if !vm.connectionOK {
                    Button(action: { vm.onReconnect?() }) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(DesignTokens.labelSecondary)
                    }
                    .buttonStyle(.plain)
                }
                Circle()
                    .fill(vm.connectionOK ? DesignTokens.connected : DesignTokens.disconnected)
                    .frame(width: 8, height: 8)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var volumeSection: some View {
        VStack(spacing: 16) {
            Text("VOLUME")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DesignTokens.labelSecondary)
                .kerning(1.1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)

            HStack(spacing: 20) {
                volumeAdjustButton(up: false)
                VStack(spacing: 12) {
                    VolumeRing(volume: vm.volume, muted: vm.muted)
                        .frame(width: 232, height: 232)
                    muteButton
                }
                volumeAdjustButton(up: true)
            }
        }
    }

    private func volumeAdjustButton(up: Bool) -> some View {
        ContinuousButton(
            onBegin: { vm.beginHoldVolume(up: up) },
            onEnd: { vm.endHoldVolume() }
        ) {
            Image(systemName: up ? "plus" : "minus")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 48, height: 48)
                .background(DesignTokens.buttonBackground)
                .clipShape(Circle())
                .overlay(Circle().stroke(DesignTokens.buttonStroke, lineWidth: 0.5))
        }
    }

    private var muteButton: some View {
        Button(action: { vm.toggleMute() }) {
            ZStack {
                Circle()
                    .fill(vm.muted ? Color.red.opacity(0.18) : DesignTokens.buttonBackground)
                    .frame(width: 40, height: 40)
                    .overlay(Circle().stroke(DesignTokens.buttonStroke, lineWidth: 0.5))
                Image(systemName: vm.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 16))
                    .foregroundColor(vm.muted ? .red : DesignTokens.iconDimmed)
            }
        }
        .buttonStyle(.plain)
    }

    private var playbackSection: some View {
        VStack(spacing: 14) {
            Text("PLAYBACK")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DesignTokens.labelSecondary)
                .kerning(1.1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)

            MediaControlRow(vm: vm)
        }
    }
}
