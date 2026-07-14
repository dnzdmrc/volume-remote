import SwiftUI

struct VolumeRing: View {
    @Environment(AppTheme.self) var ds

    let volume: Int
    let muted: Bool

    private var fraction: Double {
        muted ? 0 : Double(max(0, min(100, volume))) / 100.0
    }

    // Inlined from native DS enum
    private let ringSize: CGFloat        = 232
    private let ringStroke: CGFloat      = 18
    private let volumeNumberSize: CGFloat = 92

    // MARK: — Animation state (shared across all dial variants)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var dotPulse:       Int     = 0
    @State private var lastDotPulse:   Date    = .distantPast
    @State private var flowerRotation: Double  = 0
    @State private var centerScale:    CGFloat = 1.0
    @State private var wavePhase:      Double  = 0.0
    @State private var lidAngle:       Double  = 0.0

    var body: some View {
        Group {
            if ds.cuteMode {
                cuteRing
            } else {
                normalRing
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume")
        .accessibilityValue(muted ? "Muted" : "\(volume) percent")
    }

    // MARK: — Normal ring

    private var normalRing: some View {
        ZStack {
            Circle()
                .stroke(ds.hairline, lineWidth: ringStroke)
                .frame(width: ringSize, height: ringSize)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    muted ? ds.danger.opacity(0.25) : ds.accent,
                    style: StrokeStyle(lineWidth: ringStroke, lineCap: .round)
                )
                .frame(width: ringSize, height: ringSize)
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.2), value: fraction)

            VStack(spacing: 2) {
                if muted {
                    Text("—")
                        .font(.system(size: volumeNumberSize, weight: .thin, design: ds.fontDesign))
                        .foregroundColor(ds.danger)
                        .monospacedDigit()
                } else {
                    Text("\(volume)")
                        .font(.system(size: volumeNumberSize, weight: .thin, design: ds.fontDesign))
                        .foregroundColor(ds.fg)
                        .monospacedDigit()
                        .tracking(volumeNumberSize * -0.045)
                }
            }
        }
        .frame(width: ringSize, height: ringSize)
    }

    // MARK: — Cute ring (branches on dialStyle)

    @ViewBuilder
    private var cuteRing: some View {
        switch ds.cuteDialStyle {
        case .ring:   cuteRingDial
        case .flower: cuteFlowerDial
        case .jar:    cuteJarDial
        }
    }

    // ── Ring dial ────────────────────────────────────────────────
    // Two-spring system: arc=smooth, dot=snappy.
    // Dot gets a settle-pulse (KeyframeAnimator) on each volume change.

    private var cuteRingDial: some View {
        let size    = ringSize
        let stroke: CGFloat = 22
        // Arc frame sized so stroke fits within `size`; dot offset matches this radius.
        let arcSize = size - stroke   // 210
        let radius  = arcSize / 2     // 105

        return ZStack {
            // Track
            Circle()
                .stroke(ds.surface2, lineWidth: stroke)
                .frame(width: arcSize, height: arcSize)

            // Fill arc — smooth spring (low bounce, tracks volume cleanly)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    muted ? ds.danger : ds.accentDeep,
                    style: StrokeStyle(lineWidth: stroke, lineCap: .round)
                )
                .frame(width: arcSize, height: arcSize)
                .rotationEffect(.degrees(-90))
                .animation(ds.cuteSpringSmooth, value: fraction)

            // Endpoint charm — always in tree so SwiftUI identity never breaks
            let angle = (fraction * 360 - 90) * Double.pi / 180
            KeyframeAnimator(initialValue: CGFloat(1.0), trigger: dotPulse) { scale in
                Circle()
                    .fill(ds.accent)
                    .overlay(Circle().strokeBorder(ds.fg, lineWidth: 2))
                    .frame(width: stroke + 6, height: stroke + 6)
                    .scaleEffect(scale)
                    .offset(x: cos(angle) * Double(radius),
                            y: sin(angle) * Double(radius))
                    .animation(ds.cuteSpringSnappy, value: fraction)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(CGFloat(1.0), duration: 0)
                    SpringKeyframe(CGFloat(1.25), duration: 0.10)
                    SpringKeyframe(CGFloat(0.92), duration: 0.10)
                    SpringKeyframe(CGFloat(1.0),  duration: 0.12)
                }
            }

            // Center content
            VStack(spacing: 4) {
                if ds.cuteMascotOn {
                    MascotView(
                        size: 36,
                        mood: mascotMood,
                        bodyColor: ds.cutePalette.accent,
                        inkColor: ds.cutePalette.ink
                    )
                }
                Text(muted ? "—" : "\(volume)")
                    .font(.system(size: ds.cuteMascotOn ? 42 : 52, design: .serif).italic())
                    .foregroundColor(muted ? ds.danger : ds.fg)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(ds.cuteSpringMicro, value: volume)
            }
        }
        .frame(width: size, height: size)
        .onChange(of: volume) {
            let now = Date()
            guard now.timeIntervalSince(lastDotPulse) > 0.4 else { return }
            lastDotPulse = now
            dotPulse += 1
        }
    }

    // ── Flower / petal dial ──────────────────────────────────────
    // 6 petals bloom as volume rises. Slow continuous rotation (90 s/rev).
    // Even petals: smooth spring. Odd petals: snappy spring. 28 ms stagger.

    private var cuteFlowerDial: some View {
        let size    = ringSize
        let count   = 6
        let bloom   = CGFloat(0.45 + fraction * 0.55)
        let offsetY = 50 * bloom

        return ZStack {
            // Petal cluster — slow rotation wraps the inner ZStack
            ZStack {
                ForEach(0..<count, id: \.self) { i in
                    Ellipse()
                        .fill(i % 2 == 0 ? ds.accent : ds.cuteLavender)
                        .overlay(Ellipse().strokeBorder(ds.fg, lineWidth: 2))
                        .frame(width: 72, height: 112)
                        .scaleEffect(bloom)
                        .offset(y: -offsetY)
                        .rotationEffect(.degrees(Double(i) * 60.0))
                        .animation(
                            (i % 2 == 0 ? ds.cuteSpringSmooth : ds.cuteSpringSnappy)
                                .delay(Double(i) * 0.028),
                            value: bloom
                        )
                }
            }
            .rotationEffect(.degrees(flowerRotation))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 90).repeatForever(autoreverses: false)) {
                    flowerRotation = 360
                }
            }
            .onDisappear { flowerRotation = 0 }

            // Center disc — pulses on volume change
            Circle()
                .fill(ds.cuteButter)
                .overlay(Circle().strokeBorder(ds.fg, lineWidth: 2))
                .shadow(color: ds.fg.opacity(0.12), radius: 0, x: 0, y: 2)
                .frame(width: 72, height: 72)
                .scaleEffect(centerScale)

            // Number (+ optional mascot inside center disc)
            VStack(spacing: 2) {
                if ds.cuteMascotOn {
                    MascotView(size: 22, mood: mascotMood,
                               bodyColor: ds.cutePalette.accent,
                               inkColor: ds.cutePalette.ink,
                               enableIdleAnimations: false)
                }
                Text(muted ? "—" : "\(volume)")
                    .font(.system(size: ds.cuteMascotOn ? 22 : 34, design: .serif).italic())
                    .foregroundColor(muted ? ds.danger : ds.fg)
                    .contentTransition(.numericText())
                    .animation(ds.cuteSpringMicro, value: volume)
            }
        }
        .frame(width: size, height: size)
        .onChange(of: volume) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { centerScale = 1.12 }
            withAnimation(ds.cuteSpringSmooth.delay(0.08)) { centerScale = 1.0 }
        }
    }

    // ── Jar dial ─────────────────────────────────────────────────
    // Two-layer lid wobbles on large volume jump (>8 pts).
    // Liquid uses LiquidFillShape (GPU path, no layout cost).
    // Wave surface oscillates continuously via phase animation.

    private var cuteJarDial: some View {
        let size      = ringSize
        let jarW: CGFloat = 116
        let jarH: CGFloat = 158
        let lidOuterW = jarW + 12
        let lidOuterH: CGFloat = 22
        let lidRimW   = jarW - 8
        let lidRimH: CGFloat = 10
        let jarBodyR: CGFloat = 22
        let jarTopR:  CGFloat = 8

        return ZStack {
            // Lid inner rim (lavenderDeep)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color(hex: "9B86CD"))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(ds.fg, lineWidth: 2))
                .frame(width: lidRimW, height: lidRimH)
                .offset(y: -(jarH / 2 + 8))

            // Lid outer — wobbles on significant volume jump
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(ds.cuteLavender)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(ds.fg, lineWidth: 2))
                .frame(width: lidOuterW, height: lidOuterH)
                .offset(y: -(jarH / 2 + lidOuterH / 2))
                .rotationEffect(.degrees(lidAngle))

            // Jar body background
            UnevenRoundedRectangle(
                topLeadingRadius: jarTopR, bottomLeadingRadius: jarBodyR,
                bottomTrailingRadius: jarBodyR, topTrailingRadius: jarTopR
            )
            .fill(ds.surface)
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: jarTopR, bottomLeadingRadius: jarBodyR,
                    bottomTrailingRadius: jarBodyR, topTrailingRadius: jarTopR
                )
                .strokeBorder(ds.fg, lineWidth: 2)
            )
            .shadow(color: ds.fg.opacity(0.14), radius: 0, x: 0, y: 3)
            .frame(width: jarW, height: jarH)

            // Liquid fill — GPU path animation, no layout cost
            LiquidFillShape(fillFraction: fraction)
                .fill(muted ? ds.danger.opacity(0.3) : ds.accent)
                .frame(width: jarW - 4, height: jarH - 4)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: jarTopR - 1, bottomLeadingRadius: jarBodyR - 1,
                        bottomTrailingRadius: jarBodyR - 1, topTrailingRadius: jarTopR - 1
                    )
                )
                .animation(ds.cuteSpringSmooth, value: fraction)

            // Wavy shimmer — phase driven by onAppear linear animation,
            // fillFraction driven by spring animation; AnimatablePair composes both.
            if fraction > 0.02 {
                JarWaveShape(fillFraction: fraction, phase: wavePhase)
                    .fill((muted ? ds.danger : ds.accentDeep).opacity(0.4))
                    .frame(width: jarW - 4, height: jarH - 4)
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: jarTopR - 1, bottomLeadingRadius: jarBodyR - 1,
                            bottomTrailingRadius: jarBodyR - 1, topTrailingRadius: jarTopR - 1
                        )
                    )
                    .animation(ds.cuteSpringSmooth, value: fraction)
            }

            // Mascot (floats above label, inside jar body)
            if ds.cuteMascotOn {
                MascotView(size: 26, mood: mascotMood,
                           bodyColor: ds.cutePalette.accent,
                           inkColor: ds.cutePalette.ink,
                           enableIdleAnimations: false)
                    .offset(y: -28)
            }

            // Label box
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(ds.surface)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(ds.fg, lineWidth: 1.5))
                .frame(width: jarW - 20, height: 50)
                .offset(y: 18)

            // Volume number in label — digit roll crossfade
            VStack(spacing: 1) {
                Text(muted ? "—" : "\(volume)")
                    .font(.system(size: 28, design: .serif).italic())
                    .foregroundColor(muted ? ds.danger : ds.fg)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(ds.cuteSpringMicro, value: volume)
                Text("volume")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(ds.fg2)
                    .kerning(1.5)
            }
            .offset(y: 18)
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 3).repeatForever(autoreverses: true)) {
                wavePhase = .pi
            }
        }
        .onDisappear { wavePhase = 0 }
        .onChange(of: fraction) { old, new in
            guard abs(new - old) > 0.08 else { return }
            withAnimation(ds.cuteSpringSnappy) { lidAngle = 2.0 }
            withAnimation(ds.cuteSpringSmooth.delay(0.15)) { lidAngle = 0.0 }
        }
    }

    // MARK: — Mascot mood from volume

    private var mascotMood: MascotMood {
        if muted { return .mute }
        if volume >= 80 { return .shout }
        if volume >= 40 { return .happy }
        return .idle
    }
}

// MARK: — Liquid fill shape (GPU path, no layout cost)

private struct LiquidFillShape: Shape {
    var fillFraction: Double

    var animatableData: Double {
        get { fillFraction }
        set { fillFraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let fillH = rect.height * CGFloat(max(0, fillFraction))
        let y = rect.height - fillH
        return Path(CGRect(x: rect.minX, y: y, width: rect.width, height: fillH))
    }
}

// MARK: — Jar wave shape (animatable fill + phase)

private struct JarWaveShape: Shape {
    var fillFraction: Double
    var phase: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(fillFraction, phase) }
        set { fillFraction = newValue.first; phase = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        guard fillFraction > 0.02 else { return Path() }
        let fillH = rect.height * CGFloat(fillFraction)
        let waveY = rect.height - fillH

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: waveY))

        let segW = rect.width / 4
        for seg in 0..<4 {
            let x1 = CGFloat(seg) * segW + segW / 2
            let x2 = CGFloat(seg + 1) * segW
            let amp: CGFloat = 4
            let cy = waveY - amp * sin(CGFloat(phase) + CGFloat(seg) * .pi / 2)
            path.addQuadCurve(to: CGPoint(x: x2, y: waveY),
                              control: CGPoint(x: x1, y: cy))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
