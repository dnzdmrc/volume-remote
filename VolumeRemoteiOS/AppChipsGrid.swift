import SwiftUI
import VolumeRemoteShared
import VolumeRemoteViewModel

struct AppChipsGrid: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: RemoteViewModel

    private let apps: [AppTarget] = AppTarget.allCases

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if ds.cuteMode {
                    Text("apps")
                        .font(.system(size: 14, design: .serif).italic())
                        .foregroundColor(ds.fg2)
                } else {
                    Text("Apps")
                        .font(.system(size: ds.labelSize, weight: .semibold, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                        .textCase(.uppercase)
                        .kerning(1.1)
                }
                Spacer()
                if let hint = vm.appHintText {
                    Text(hint)
                        .font(.system(size: ds.labelSize, weight: .medium, design: ds.fontDesign))
                        .foregroundColor(ds.accent)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: vm.appHintText)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ],
                spacing: 10
            ) {
                ForEach(Array(apps.enumerated()), id: \.element.rawValue) { index, app in
                    AppChip(app: app, index: index, action: { vm.launchApp(app) })
                }
            }
        }
    }
}

private struct AppChip: View {
    @Environment(AppTheme.self) var ds
    let app: AppTarget
    var index: Int = 0
    let action: () -> Void

    @State private var pressed  = false
    @State private var appeared = false

    var body: some View {
        if ds.cuteMode {
            cuteChip
        } else {
            normalChip
        }
    }

    private var normalChip: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                AppLogo(app: app)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                Text(app.displayName)
                    .font(.system(size: ds.labelSize, weight: .medium, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(app.keyLabel)
                    .font(.system(size: ds.captionSize, weight: .regular, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(pressed ? ds.surface2 : ds.surface)
            .cornerRadius(ds.buttonRadius)
            .overlay(
                RoundedRectangle(cornerRadius: ds.buttonRadius)
                    .stroke(ds.hairline, lineWidth: 0.5)
            )
            .scaleEffect(pressed ? 0.95 : 1.0)
        }
        .buttonStyle(ChipPressStyle(pressed: $pressed))
        .animation(.easeInOut(duration: 0.12), value: pressed)
        .accessibilityLabel("Open \(app.displayName) shortcut")
    }

    private var cuteChip: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                AppLogo(app: app)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                Text(app.displayName)
                    .font(.system(size: ds.labelSize, weight: .semibold, design: .rounded))
                    .foregroundColor(ds.fg)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(app.keyLabel)
                    .font(.system(size: ds.captionSize, design: .monospaced))
                    .foregroundColor(ds.fg3)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(ds.surface)
            .clipShape(RoundedRectangle(cornerRadius: ds.buttonRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ds.buttonRadius, style: .continuous)
                    .strokeBorder(ds.fg, lineWidth: pressed ? 1 : 2)
            )
            .shadow(color: ds.fg.opacity(pressed ? 0 : 0.14), radius: 0, x: 0, y: pressed ? 0 : 3)
            .offset(y: pressed ? 2 : 0)
            .scaleEffect(pressed ? 0.94 : 1.0)
            .scaleEffect(appeared ? 1.0 : 0.88)
            .opacity(appeared ? 1 : 0)
        }
        .buttonStyle(ChipPressStyle(pressed: $pressed))
        .animation(ds.springAnimation, value: pressed)
        .accessibilityLabel("Open \(app.displayName) shortcut")
        .onAppear {
            guard !appeared else { return }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.62)
                .delay(Double(index) * 0.030)) {
                appeared = true
            }
        }
    }
}

private struct ChipPressStyle: ButtonStyle {
    @Binding var pressed: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, newVal in pressed = newVal }
    }
}

private struct AppLogo: View {
    let app: AppTarget

    var body: some View {
        let bc = app.brandColor
        let color = Color(red: bc.r, green: bc.g, blue: bc.b)

        ZStack {
            switch app {
            case .youtube:
                RoundedRectangle(cornerRadius: 5)
                    .fill(color)
                    .frame(width: 28, height: 20)
                Image(systemName: "play.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
            case .prime:
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(color)
            case .hbo:
                Text("H")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(color)
            case .netflix:
                Text("N")
                    .font(.system(size: 22, weight: .bold, design: .serif))
                    .foregroundColor(color)
            case .disney:
                Image(systemName: "star.fill")
                    .font(.system(size: 22))
                    .foregroundColor(color)
            case .fullscreen:
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 18))
                    .foregroundColor(color)
            }
        }
    }
}
