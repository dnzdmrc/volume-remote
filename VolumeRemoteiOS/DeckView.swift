import SwiftUI

struct DeckView: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: DeckViewModel

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    private func cuteAccent(for index: Int) -> Color {
        let i = index % 9
        if i == 8 { return ds.accentDeep }
        switch i % 4 {
        case 0:  return ds.accent
        case 1:  return ds.cuteLavender
        case 2:  return ds.cuteButter
        default: return ds.cuteMatcha
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {

                HStack {
                    if ds.cuteMode {
                        Text("deck")
                            .font(.system(size: ds.sectionTitleSize, design: .serif).italic())
                            .foregroundColor(ds.fg)
                    } else {
                        Text("Deck")
                            .font(.system(size: ds.sectionTitleSize, weight: .semibold, design: ds.fontDesign))
                            .foregroundColor(ds.fg)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 20)

                appNavigatorSection

                Spacer(minLength: 16)

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Array(deckPresets.enumerated()), id: \.element.id) { index, action in
                        if ds.cuteMode {
                            CuteDeckButton(action: action, accentColor: cuteAccent(for: index)) {
                                vm.fire(action)
                            }
                        } else {
                            DeckButton(action: action) { vm.fire(action) }
                        }
                    }
                }
                .padding(.horizontal, 20)

                Spacer(minLength: 20)
            }
        }
        .background(ds.background)
        .overlay(alignment: .top) {
            if let banner = vm.errorBanner {
                ErrorBannerView(banner: banner) { vm.errorBanner = nil }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: vm.errorBanner)
        .onAppear { vm.loadRunningApps() }
    }

    private var appNavigatorSection: some View {
        VStack(spacing: 8) {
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
                if vm.runningAppsStale {
                    Text("stale").font(.system(size: ds.captionSize)).foregroundColor(.orange)
                }
                Spacer()
                Button(action: { vm.loadRunningApps() }) {
                    HStack(spacing: 4) {
                        if vm.runningAppsLoading {
                            ProgressView().scaleEffect(0.7).tint(ds.fg3)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: ds.labelSize, weight: .medium, design: ds.fontDesign))
                                .foregroundColor(vm.runningAppsStale ? .orange : ds.fg3)
                        }
                        Text(ds.cuteMode ? "refresh ♻" : "Refresh")
                            .font(.system(size: ds.labelSize,
                                          design: ds.cuteMode ? .serif : ds.fontDesign))
                            .italic(ds.cuteMode)
                            .foregroundColor(vm.runningAppsStale ? .orange : ds.fg3)
                    }
                }
                .disabled(vm.runningAppsLoading)
            }

            if vm.runningApps.isEmpty {
                Text(vm.runningAppsLoading
                     ? (ds.cuteMode ? "loading… ♡" : "Loading…")
                     : (ds.cuteMode ? "not connected" : "Not connected"))
                    .font(ds.cuteMode
                          ? .system(size: 13, design: .serif).italic()
                          : .system(size: 13, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                appsListView
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private var appsListView: some View {
        if ds.cuteMode {
            VStack(spacing: 1) {
                ForEach(vm.runningApps) { app in
                    HStack(spacing: 0) {
                        Button(action: { vm.activateApp(app) }) {
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(app.isActive ? ds.accent : ds.surface2)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .strokeBorder(ds.fg, lineWidth: 1.5)
                                        )
                                    Text(String(app.name.prefix(1)))
                                        .font(.system(size: 11, design: .serif).italic())
                                        .foregroundColor(ds.fg)
                                }
                                .frame(width: 22, height: 22)

                                Text(app.name)
                                    .font(.system(size: ds.bodySize, weight: app.isActive ? .semibold : .regular,
                                                  design: ds.fontDesign))
                                    .foregroundColor(app.isActive ? ds.fg : ds.fg2)
                                Spacer()
                                if app.isActive {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 11))
                                        .foregroundColor(ds.accentDeep)
                                }
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 4)
                            .padding(.vertical, 13)
                            .background(ds.surface)
                        }
                        .buttonStyle(.plain)

                        Button(action: {
                            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                            vm.quitApp(app)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: ds.labelSize, weight: .semibold))
                                .foregroundColor(ds.fg3)
                                .frame(width: 40, height: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(maxHeight: .infinity)
                        .background(ds.surface)
                    }
                    Divider().background(ds.hairline).padding(.leading, 46)
                }
            }
            .cornerRadius(ds.buttonRadius)
            .overlay(
                RoundedRectangle(cornerRadius: ds.buttonRadius)
                    .strokeBorder(ds.fg, lineWidth: 2)
            )
            .shadow(color: ds.fg.opacity(0.12), radius: 0, x: 0, y: 2)
        } else {
            VStack(spacing: 1) {
                ForEach(vm.runningApps) { app in
                    HStack(spacing: 0) {
                        Button(action: { vm.activateApp(app) }) {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(app.isActive ? ds.good : ds.fg3.opacity(0.3))
                                    .frame(width: 7, height: 7)
                                Text(app.name)
                                    .font(.system(size: ds.bodySize, weight: app.isActive ? .semibold : .regular, design: ds.fontDesign))
                                    .foregroundColor(app.isActive ? ds.fg : ds.fg2)
                                Spacer()
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 4)
                            .padding(.vertical, 11)
                            .background(ds.surface)
                        }
                        .buttonStyle(.plain)
                        Button(action: {
                            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                            vm.quitApp(app)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: ds.labelSize, weight: .semibold, design: ds.fontDesign))
                                .foregroundColor(ds.fg3)
                                .frame(width: 40, height: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(maxHeight: .infinity)
                        .background(ds.surface)
                    }
                    Divider().background(ds.hairline).padding(.leading, 31)
                }
            }
            .cornerRadius(ds.buttonRadius)
            .overlay(RoundedRectangle(cornerRadius: ds.buttonRadius).stroke(ds.hairline, lineWidth: 0.5))
        }
    }
}

// MARK: — Normal DeckButton
private struct DeckButton: View {
    @Environment(AppTheme.self) var ds
    let action: DeckAction
    let onTap: () -> Void
    @State private var pressed = false

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                Image(systemName: action.icon)
                    .font(.system(size: 22, weight: .medium, design: ds.fontDesign))
                    .foregroundColor(ds.accent)
                    .frame(height: 28)
                Text(action.label)
                    .font(.system(size: 12, weight: .semibold, design: ds.fontDesign))
                    .foregroundColor(ds.fg)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(action.shortcut)
                    .font(.system(size: ds.captionSize, weight: .regular, design: .monospaced))
                    .foregroundColor(ds.fg3)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 88)
            .background(pressed ? ds.surface2 : ds.surface)
            .cornerRadius(ds.cardRadius)
            .overlay(
                RoundedRectangle(cornerRadius: ds.cardRadius)
                    .stroke(ds.hairline, lineWidth: 0.5)
            )
            .scaleEffect(pressed ? 0.93 : 1.0)
        }
        .buttonStyle(DeckPressStyle(pressed: $pressed))
        .animation(.easeInOut(duration: 0.1), value: pressed)
    }
}

// MARK: — Cute DeckButton
private struct CuteDeckButton: View {
    @Environment(AppTheme.self) var ds
    let action: DeckAction
    let accentColor: Color
    let onTap: () -> Void
    @State private var pressed = false

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(accentColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(ds.fg, lineWidth: 1.5)
                        )
                        .frame(width: 38, height: 38)
                    Image(systemName: action.icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(ds.fg)
                }
                Text(action.label)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(ds.fg)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(action.shortcut)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(ds.fg3)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 94)
            .background(ds.surface)
            .clipShape(RoundedRectangle(cornerRadius: ds.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ds.cardRadius, style: .continuous)
                    .strokeBorder(ds.fg, lineWidth: pressed ? 1 : 2)
            )
            .shadow(color: ds.fg.opacity(pressed ? 0 : 0.14), radius: 0, x: 0, y: pressed ? 0 : 3)
            .offset(y: pressed ? 2 : 0)
            .scaleEffect(pressed ? 0.95 : 1.0)
        }
        .buttonStyle(DeckPressStyle(pressed: $pressed))
        .animation(ds.springAnimation, value: pressed)
    }
}

private struct DeckPressStyle: ButtonStyle {
    @Binding var pressed: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, newVal in pressed = newVal }
    }
}
