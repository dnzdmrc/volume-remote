import SwiftUI

// MARK: — Mascot

enum MascotMood {
    case idle, happy, mute, shout
}

/// Rounded speaker-character mascot drawn in Canvas.
/// Tints with foregroundColor in tinted contexts (lock screen).
struct MascotView: View {
    var size: CGFloat = 52
    var mood: MascotMood = .idle
    var bodyColor: Color = Color(hex: "F2C6D2")
    var inkColor: Color  = Color(hex: "282B4A")
    var enableIdleAnimations: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Base perpetual motion
    @State private var bobOffset:    CGFloat     = 0
    @State private var tiltAngle:    Double      = 0
    @State private var breathScale:  CGFloat     = 1.0
    // Reaction transforms (compose on top of base via separate modifiers)
    @State private var rxScaleX:     CGFloat     = 1.0
    @State private var rxScaleY:     CGFloat     = 1.0
    @State private var rxRotation:   Double      = 0
    @State private var rxOffsetY:    CGFloat     = 0
    // Face override for tap flash
    @State private var overrideMood: MascotMood? = nil

    private var activeMood: MascotMood { overrideMood ?? mood }

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width, _ = sz.height
            let scale = w / 56.0

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: x * scale, y: y * scale) }
            func sz2(_ w2: CGFloat, _ h2: CGFloat) -> CGSize { .init(width: w2 * scale, height: h2 * scale) }

            // body
            let bodyRect = CGRect(x: 6*scale, y: 10*scale, width: 44*scale, height: 40*scale)
            let body = Path(roundedRect: bodyRect, cornerRadius: 14*scale)
            ctx.fill(body, with: .color(bodyColor))
            ctx.stroke(body, with: .color(inkColor), lineWidth: 2*scale)

            // highlight
            let hlRect = CGRect(x: 10*scale, y: 13*scale, width: 14*scale, height: 4*scale)
            ctx.fill(Path(roundedRect: hlRect, cornerRadius: 2*scale),
                     with: .color(.white.opacity(0.6)))

            // grille dots
            let dotPositions: [(CGFloat, CGFloat)] = [(42,18),(46,18),(42,22),(46,22)]
            for (dx, dy) in dotPositions {
                let r: CGFloat = 1.4 * scale
                ctx.fill(Path(ellipseIn: CGRect(x: (dx-r/scale)*scale, y: (dy-r/scale)*scale,
                                                width: r*2, height: r*2)),
                         with: .color(inkColor.opacity(0.4)))
            }

            // eyes
            let eyeY: CGFloat = (activeMood == .mute ? 26 : 28) * scale
            if activeMood == .happy {
                var lEye = Path(); lEye.move(to: pt(19, 27)); lEye.addQuadCurve(to: pt(25, 27), control: pt(22, 22))
                var rEye = Path(); rEye.move(to: pt(31, 27)); rEye.addQuadCurve(to: pt(37, 27), control: pt(34, 22))
                ctx.stroke(lEye, with: .color(inkColor), style: StrokeStyle(lineWidth: 2.4*scale, lineCap: .round))
                ctx.stroke(rEye, with: .color(inkColor), style: StrokeStyle(lineWidth: 2.4*scale, lineCap: .round))
            } else {
                let ex1 = CGRect(x: (22-2.2)*scale, y: eyeY - 2.6*scale, width: 4.4*scale, height: 5.2*scale)
                let ex2 = CGRect(x: (34-2.2)*scale, y: eyeY - 2.6*scale, width: 4.4*scale, height: 5.2*scale)
                ctx.fill(Path(ellipseIn: ex1), with: .color(inkColor))
                ctx.fill(Path(ellipseIn: ex2), with: .color(inkColor))
                ctx.fill(Path(ellipseIn: CGRect(x: 22.1*scale, y: (eyeY/scale-1.6)*scale, width: 1.4*scale, height: 1.4*scale)), with: .color(.white))
                ctx.fill(Path(ellipseIn: CGRect(x: 34.1*scale, y: (eyeY/scale-1.6)*scale, width: 1.4*scale, height: 1.4*scale)), with: .color(.white))
            }

            // cheeks
            ctx.fill(Path(ellipseIn: CGRect(x: (17-3)*scale, y: (34-2)*scale, width: 6*scale, height: 4*scale)),
                     with: .color(Color(hex: "F4A4B8").opacity(0.7)))
            ctx.fill(Path(ellipseIn: CGRect(x: (39-3)*scale, y: (34-2)*scale, width: 6*scale, height: 4*scale)),
                     with: .color(Color(hex: "F4A4B8").opacity(0.7)))

            // mouth
            var mouth = Path()
            switch activeMood {
            case .shout:
                mouth.move(to: pt(22, 36)); mouth.addQuadCurve(to: pt(34, 36), control: pt(28, 44))
            case .happy:
                mouth.move(to: pt(22, 35)); mouth.addQuadCurve(to: pt(34, 35), control: pt(28, 40))
            case .mute:
                mouth.move(to: pt(24, 36)); mouth.addLine(to: pt(32, 36))
            default:
                mouth.move(to: pt(24, 36)); mouth.addQuadCurve(to: pt(32, 36), control: pt(28, 39))
            }
            ctx.stroke(mouth, with: .color(inkColor),
                       style: StrokeStyle(lineWidth: 2.2*scale, lineCap: .round, lineJoin: .round))

            // feet
            ctx.fill(Path(roundedRect: CGRect(x: 14*scale, y: 48*scale, width: 8*scale, height: 4*scale),
                          cornerRadius: 2*scale), with: .color(inkColor))
            ctx.fill(Path(roundedRect: CGRect(x: 34*scale, y: 48*scale, width: 8*scale, height: 4*scale),
                          cornerRadius: 2*scale), with: .color(inkColor))

            // sound wave for shout
            if activeMood == .shout {
                var w1 = Path(); w1.move(to: pt(52, 22)); w1.addQuadCurve(to: pt(52, 34), control: pt(55, 28))
                var w2 = Path(); w2.move(to: pt(55, 18)); w2.addQuadCurve(to: pt(55, 38), control: pt(60, 28))
                ctx.stroke(w1, with: .color(Color(hex: "7FA869")), style: StrokeStyle(lineWidth: 2*scale, lineCap: .round))
                ctx.stroke(w2, with: .color(Color(hex: "7FA869")), style: StrokeStyle(lineWidth: 2*scale, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        // Each pair of modifiers is independent — separate @State drives separate animation channel.
        .scaleEffect(x: rxScaleX, y: rxScaleY)
        .scaleEffect(breathScale)
        .rotationEffect(.degrees(rxRotation))
        .rotationEffect(.degrees(tiltAngle))
        .offset(y: rxOffsetY)
        .offset(y: bobOffset)
        .contentShape(Circle())
        .onTapGesture { triggerTap() }
        .onAppear {
            guard enableIdleAnimations, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                bobOffset = -4
                tiltAngle = 1.5
            }
            withAnimation(.easeInOut(duration: 4.4).repeatForever(autoreverses: true)) {
                breathScale = 1.035
            }
        }
        .task {
            guard enableIdleAnimations, !reduceMotion else { return }
            while !Task.isCancelled {
                let wait = UInt64.random(in: 7_000_000_000...12_000_000_000)
                try? await Task.sleep(nanoseconds: wait)
                guard !Task.isCancelled else { return }
                Bool.random() ? triggerWiggle() : triggerHop()
            }
        }
    }

    // MARK: — Tap reaction: squash → stretch → settle + surprised face flash

    private func triggerTap() {
        overrideMood = .shout
        withAnimation(.easeOut(duration: 0.07)) {
            rxScaleX = 1.35; rxScaleY = 0.65; rxOffsetY = 4
        }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.40).delay(0.07)) {
            rxScaleX = 0.82; rxScaleY = 1.28; rxOffsetY = -7
        }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.55).delay(0.22)) {
            rxScaleX = 1.0; rxScaleY = 1.0; rxOffsetY = 0
        }
        Task {
            try? await Task.sleep(nanoseconds: 420_000_000)
            overrideMood = nil
        }
    }

    // MARK: — Idle: wiggle (head-shake) or hop (happy bounce)

    private func triggerWiggle() {
        withAnimation(.easeOut(duration: 0.07))                               { rxRotation = -10 }
        withAnimation(.spring(response: 0.10, dampingFraction: 0.30).delay(0.07)) { rxRotation =  10 }
        withAnimation(.spring(response: 0.12, dampingFraction: 0.35).delay(0.17)) { rxRotation = -7  }
        withAnimation(.spring(response: 0.14, dampingFraction: 0.45).delay(0.27)) { rxRotation =  4  }
        withAnimation(.spring(response: 0.18, dampingFraction: 0.60).delay(0.35)) { rxRotation =  0  }
    }

    private func triggerHop() {
        withAnimation(.easeOut(duration: 0.13)) {
            rxOffsetY = -10; rxScaleX = 0.90; rxScaleY = 1.14
        }
        withAnimation(.spring(response: 0.26, dampingFraction: 0.48).delay(0.13)) {
            rxOffsetY = 0; rxScaleX = 1.12; rxScaleY = 0.86
        }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.60).delay(0.30)) {
            rxScaleX = 1.0; rxScaleY = 1.0
        }
    }
}

// MARK: — StickerButtonStyle

/// Cute mode's signature button: cream fill + 2pt indigo outline + hard 3pt drop shadow.
/// Press: shadow collapses, card translates y+3.
struct StickerButtonStyle: ButtonStyle {
    var fill: Color
    var ink: Color
    var radius: CGFloat = 22

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(ink, lineWidth: 2)
                    )
            )
            .shadow(
                color: ink.opacity(configuration.isPressed ? 0 : 0.18),
                radius: 0, x: 0, y: configuration.isPressed ? 0 : 3
            )
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(
                configuration.isPressed
                    ? .easeOut(duration: 0.10)
                    : .spring(response: 0.32, dampingFraction: 0.52),
                value: configuration.isPressed
            )
    }
}

// MARK: — CuteCardModifier

/// Apply to any container to get the sticker card look.
struct CuteCard: ViewModifier {
    var fill: Color
    var ink: Color
    var radius: CGFloat = 22
    var shadowOpacity: Double = 0.18

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(ink, lineWidth: 2)
                    )
                    .shadow(color: ink.opacity(shadowOpacity), radius: 0, x: 0, y: 3)
            )
    }
}

extension View {
    func cuteCard(fill: Color, ink: Color, radius: CGFloat = 22, shadowOpacity: Double = 0.18) -> some View {
        modifier(CuteCard(fill: fill, ink: ink, radius: radius, shadowOpacity: shadowOpacity))
    }
}

// MARK: — Cute section label

struct CuteSectionLabel: View {
    let text: String
    var color: Color = Color(hex: "282B4A").opacity(0.40)

    var body: some View {
        HStack {
            Text(text)
                .font(.system(size: 14, design: .serif))
                .italic()
                .foregroundColor(color)
            Rectangle()
                .fill(color.opacity(0.3))
                .frame(height: 0.5)
        }
    }
}

// MARK: — Cute palette swatch (for settings picker)

struct CutePaletteSwatch: View {
    let palette: CutePalette
    let isSelected: Bool
    let action: () -> Void
    /// When true, renders a compact 28×28 accent dot instead of the full 52×52 layered swatch.
    var compact: Bool = false

    var body: some View {
        Button(action: action) {
            if compact {
                Circle()
                    .fill(palette.accent)
                    .frame(width: 28, height: 28)
                    .overlay(
                        Circle().strokeBorder(
                            isSelected ? palette.ink : Color.clear,
                            lineWidth: 2
                        )
                    )
                    .accessibilityLabel(palette.displayName)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
            } else {
                VStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(palette.bg)
                            .overlay(Circle().strokeBorder(palette.ink, lineWidth: isSelected ? 2 : 1))
                            .shadow(color: palette.ink.opacity(isSelected ? 0.18 : 0), radius: 0, x: 0, y: 2)

                        Circle()
                            .fill(palette.accent)
                            .padding(8)
                            .overlay(
                                Circle()
                                    .fill(palette.accentDeep)
                                    .padding(16)
                            )
                    }
                    .frame(width: 52, height: 52)

                    Text(palette.displayName)
                        .font(.system(size: 10, weight: isSelected ? .semibold : .regular, design: .rounded))
                        .foregroundColor(isSelected ? Color(hex: "282B4A") : Color(hex: "282B4A").opacity(0.55))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .accessibilityLabel(palette.displayName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: — Cute toggle style (used in Settings for mascot + mirror toggles)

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

// MARK: — Cute polka-dot pattern (for trackpad surface)

struct CutePolkaDot: View {
    var color1: Color = Color(hex: "D7C9F0")
    var color2: Color = Color(hex: "FCE89A")
    var spacing: CGFloat = 28
    var dotSize: CGFloat = 2

    var body: some View {
        Canvas { ctx, size in
            let cols = Int(size.width / spacing) + 2
            let rows = Int(size.height / spacing) + 2
            for row in 0..<rows {
                for col in 0..<cols {
                    let offsetX: CGFloat = (row % 2 == 0) ? 0 : spacing / 2
                    let x = CGFloat(col) * spacing + offsetX
                    let y = CGFloat(row) * spacing
                    let color: Color = (row + col) % 2 == 0 ? color1 : color2
                    let rect = CGRect(x: x - dotSize/2, y: y - dotSize/2, width: dotSize, height: dotSize)
                    ctx.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
    }
}
