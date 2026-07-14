import SwiftUI
import VolumeRemoteViewModel

struct MediaControlRow: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: RemoteViewModel

    var body: some View {
        HStack(spacing: 8) {
            mediaButton(symbol: "backward.fill", size: 20, isAccent: false) {
                vm.mediaPrev()
            }
            .accessibilityLabel("Rewind 10 seconds")

            mediaButton(symbol: vm.isPlaying ? "pause.fill" : "play.fill", size: 26, isAccent: true) {
                vm.mediaTogglePlayPause()
            }
            .frame(width: 64, height: 64)
            .accessibilityLabel(vm.isPlaying ? "Pause" : "Play")

            mediaButton(symbol: "stop.fill", size: 20, isAccent: false) {
                vm.mediaStop()
            }
            .accessibilityLabel("Stop")

            mediaButton(symbol: "forward.fill", size: 20, isAccent: false) {
                vm.mediaNext()
            }
            .accessibilityLabel("Forward 10 seconds")
        }
    }

    private func mediaButton(
        symbol: String,
        size: CGFloat,
        isAccent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundColor(isAccent ? ds.accentInk : ds.fg)
                .frame(width: isAccent ? 64 : 52, height: isAccent ? 64 : 52)
                .background(isAccent ? ds.accent : ds.surface2)
                .clipShape(Circle())
                .overlay(
                    ds.cuteMode
                        ? AnyView(Circle().strokeBorder(ds.fg, lineWidth: 2))
                        : AnyView(EmptyView())
                )
                .shadow(color: ds.cuteMode ? ds.fg.opacity(0.14) : .clear, radius: 0, x: 0, y: ds.cuteMode ? 2 : 0)
        }
        .buttonStyle(.plain)
    }
}
