import SwiftUI

private let ringSize: CGFloat = 232
private let ringStroke: CGFloat = 18
private let volumeNumberSize: CGFloat = 92

struct VolumeRing: View {
    let volume: Int
    let muted: Bool

    private var fraction: Double {
        muted ? 0 : Double(max(0, min(100, volume))) / 100.0
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: ringStroke)
                .frame(width: ringSize, height: ringSize)

            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    muted ? Color.red.opacity(0.25) : Color(red: 0.81, green: 0.89, blue: 1.0),
                    style: StrokeStyle(lineWidth: ringStroke, lineCap: .round)
                )
                .frame(width: ringSize, height: ringSize)
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.2), value: fraction)

            if muted {
                Text("—")
                    .font(.system(size: volumeNumberSize, weight: .thin))
                    .foregroundColor(.red)
                    .monospacedDigit()
            } else {
                Text("\(volume)")
                    .font(.system(size: volumeNumberSize, weight: .thin))
                    .foregroundColor(.white)
                    .monospacedDigit()
                    .tracking(volumeNumberSize * -0.045)
            }
        }
        .frame(width: ringSize, height: ringSize)
    }
}
