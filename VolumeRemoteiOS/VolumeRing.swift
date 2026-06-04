import SwiftUI

struct VolumeRing: View {
    let volume: Int
    let muted: Bool

    private var fraction: Double {
        muted ? 0 : Double(max(0, min(100, volume))) / 100.0
    }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let stroke: CGFloat = size * (18.0 / 232.0)
            let textSize: CGFloat = size * (92.0 / 232.0)

            ZStack {
                Circle()
                    .stroke(DesignTokens.ringTrack, lineWidth: stroke)

                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(
                        muted ? DesignTokens.ringMuted : DesignTokens.ringFill,
                        style: StrokeStyle(lineWidth: stroke, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.2), value: fraction)

                if muted {
                    Text("—")
                        .font(.system(size: textSize, weight: .thin))
                        .foregroundColor(.red)
                        .monospacedDigit()
                } else {
                    Text("\(volume)")
                        .font(.system(size: textSize, weight: .thin))
                        .foregroundColor(.white)
                        .monospacedDigit()
                        .tracking(textSize * -0.045)
                }
            }
            .frame(width: size, height: size)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
