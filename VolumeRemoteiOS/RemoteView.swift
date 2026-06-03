import SwiftUI
import VolumeRemoteViewModel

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
        .background(Color(red: 0.03, green: 0.04, blue: 0.04))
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
                            .foregroundColor(Color.white.opacity(0.32))
                    }
                    .buttonStyle(.plain)
                }
                Circle()
                    .fill(vm.connectionOK ? Color(red: 0.42, green: 0.84, blue: 0.58) : Color(red: 1.0, green: 0.60, blue: 0.63))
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
                .foregroundColor(Color.white.opacity(0.32))
                .kerning(1.1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)

            HStack(spacing: 20) {
                volumeAdjustButton(up: false)
                VStack(spacing: 12) {
                    VolumeRing(volume: vm.volume, muted: vm.muted)
                    muteButton
                }
                volumeAdjustButton(up: true)
            }
        }
    }

    private func volumeAdjustButton(up: Bool) -> some View {
        HoldButton(
            onBegin: { vm.beginHoldVolume(up: up) },
            onEnd: { vm.endHoldVolume() }
        ) {
            Image(systemName: up ? "plus" : "minus")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 48, height: 48)
                .background(Color.white.opacity(0.045))
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.07), lineWidth: 0.5))
        }
    }

    private var muteButton: some View {
        Button(action: { vm.toggleMute() }) {
            ZStack {
                Circle()
                    .fill(vm.muted ? Color.red.opacity(0.18) : Color.white.opacity(0.045))
                    .frame(width: 40, height: 40)
                    .overlay(Circle().stroke(Color.white.opacity(0.07), lineWidth: 0.5))
                Image(systemName: vm.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 16))
                    .foregroundColor(vm.muted ? .red : Color.white.opacity(0.58))
            }
        }
        .buttonStyle(.plain)
    }

    private var playbackSection: some View {
        VStack(spacing: 14) {
            Text("PLAYBACK")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Color.white.opacity(0.32))
                .kerning(1.1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)

            MediaControlRow(vm: vm)
        }
    }
}
