import SwiftUI
import VolumeRemoteViewModel

struct MediaControlRow: View {
    @ObservedObject var vm: RemoteViewModel

    var body: some View {
        HStack(spacing: 12) {
            MediaButton(symbol: "backward.end.fill", size: 22, isAccent: false) {
                vm.mediaPause()
            }
            MediaButton(symbol: vm.isPlaying ? "pause.fill" : "play.fill", size: 28, isAccent: true) {
                vm.mediaTogglePlayPause()
            }
            .frame(width: 64, height: 64)
            MediaButton(symbol: "forward.end.fill", size: 22, isAccent: false) {
                vm.mediaPlay()
            }
        }
    }
}

private struct MediaButton: View {
    let symbol: String
    let size: CGFloat
    let isAccent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundColor(isAccent ? Color(red: 0.04, green: 0.04, blue: 0.04) : .white)
                .frame(width: isAccent ? 64 : 52, height: isAccent ? 64 : 52)
                .background(isAccent ? Color(red: 0.81, green: 0.89, blue: 1.0) : Color.white.opacity(0.045))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
