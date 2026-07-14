import SwiftUI

struct TrackpadView: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: TrackpadViewModel
    @FocusState private var keyboardFocused: Bool

    var body: some View {
        VStack(spacing: 0) {

            // Header
            HStack {
                if ds.cuteMode {
                    Text("trackpad")
                        .font(.system(size: 13, design: .serif).italic())
                        .foregroundColor(ds.fg2)
                } else {
                    Text(vm.statusLabel)
                        .font(.system(size: 13, weight: .medium, design: ds.fontDesign))
                        .foregroundColor(ds.fg2)
                        .animation(.easeInOut(duration: 0.2), value: vm.statusLabel)
                }
                Spacer()
                // Status hint in cute mode
                if ds.cuteMode {
                    Text(vm.statusLabel)
                        .font(.system(size: 11, design: .serif).italic())
                        .foregroundColor(ds.fg2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            if !vm.showKeyboard {
                trackpadSurface
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 20)
                    .transition(.opacity)
            } else {
                TextField("", text: Binding(
                    get: { vm.typeBuffer },
                    set: { newValue in
                        let old = vm.typeBuffer
                        let deletedCount = max(0, old.count - newValue.count)
                        for _ in 0 ..< deletedCount { vm.backspace() }
                        let appended = newValue.count > old.count
                            ? String(newValue.dropFirst(min(old.count, newValue.count)))
                            : ""
                        if !appended.isEmpty { vm.appendText(appended) }
                        vm.typeBuffer = newValue
                    }
                ))
                .focused($keyboardFocused)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
                .opacity(0)
                .frame(height: 0)
                .onChange(of: vm.showKeyboard) { _, show in
                    keyboardFocused = show
                }
            }

            Spacer(minLength: 12)

            // Click / Right Click row
            HStack(spacing: 10) {
                if ds.cuteMode {
                    Button(action: { vm.leftClick() }) {
                        HStack(spacing: 8) {
                            Image(systemName: "cursorarrow.click")
                                .font(.system(size: 15))
                            Text("click")
                                .font(.system(size: ds.bodySize, design: .serif).italic().weight(.semibold))
                        }
                        .foregroundColor(ds.fg)
                        .frame(maxWidth: .infinity)
                        .frame(height: ds.buttonHeight + 4)
                    }
                    .buttonStyle(StickerButtonStyle(fill: ds.accent, ink: ds.fg, radius: ds.buttonRadius))
                    .accessibilityLabel("Left click")

                    Button(action: { vm.rightClick() }) {
                        Text("right click")
                            .font(.system(size: 14, design: .serif).italic())
                            .foregroundColor(ds.fg)
                            .frame(width: 110, height: ds.buttonHeight + 4)
                    }
                    .buttonStyle(StickerButtonStyle(fill: ds.surface, ink: ds.fg, radius: ds.buttonRadius))
                    .accessibilityLabel("Right click")
                } else {
                    Button(action: { vm.leftClick() }) {
                        HStack(spacing: 8) {
                            Image(systemName: "cursorarrow.click")
                                .font(.system(size: 15, design: ds.fontDesign))
                            Text("Click")
                                .font(.system(size: ds.bodySize, weight: .semibold, design: ds.fontDesign))
                        }
                        .foregroundColor(ds.background)
                        .frame(maxWidth: .infinity)
                        .frame(height: ds.buttonHeight + 4)
                        .background(ds.accent)
                        .cornerRadius(ds.buttonRadius)
                    }
                    .accessibilityLabel("Left click")
                    Button(action: { vm.rightClick() }) {
                        Text("Right Click")
                            .font(.system(size: 14, weight: .medium, design: ds.fontDesign))
                            .foregroundColor(ds.fg)
                            .frame(width: 100, height: ds.buttonHeight + 4)
                            .background(ds.surface)
                            .cornerRadius(ds.buttonRadius)
                            .overlay(
                                RoundedRectangle(cornerRadius: ds.buttonRadius)
                                    .stroke(ds.hairline, lineWidth: 0.5)
                            )
                    }
                    .accessibilityLabel("Right click")
                }
            }
            .padding(.horizontal, 20)

            typeBar
                .padding(.horizontal, 20)
                .padding(.top, 10)

            SpecialKeysBar(vm: vm)
                .padding(.horizontal, 20)
                .padding(.top, 8)

            // Keyboard button
            Group {
                if ds.cuteMode {
                    Button(action: {
                        vm.toggleKeyboard()
                        keyboardFocused = vm.showKeyboard
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 14))
                            Text(vm.showKeyboard ? "hide keyboard" : "keyboard")
                                .font(.system(size: ds.bodySize, design: .serif).italic())
                        }
                        .foregroundColor(ds.fg)
                        .frame(maxWidth: .infinity)
                        .frame(height: ds.buttonHeight)
                    }
                    .buttonStyle(StickerButtonStyle(fill: ds.cuteMatcha, ink: ds.fg, radius: ds.buttonRadius))
                } else {
                    Button(action: {
                        vm.toggleKeyboard()
                        keyboardFocused = vm.showKeyboard
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 14, design: ds.fontDesign))
                            Text(vm.showKeyboard ? "Hide Keyboard" : "Keyboard")
                                .font(.system(size: ds.bodySize, weight: .medium, design: ds.fontDesign))
                        }
                        .foregroundColor(ds.fg)
                        .frame(maxWidth: .infinity)
                        .frame(height: ds.buttonHeight)
                        .background(ds.surface)
                        .cornerRadius(ds.buttonRadius)
                        .overlay(
                            RoundedRectangle(cornerRadius: ds.buttonRadius)
                                .stroke(ds.hairline, lineWidth: 0.5)
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 16)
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
    }

    // MARK: - Trackpad surface

    @ViewBuilder
    private var trackpadSurface: some View {
        if ds.cuteMode {
            TrackpadSurface(vm: vm)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: ds.cardRadius, style: .continuous)
                            .fill(ds.surface)
                        CutePolkaDot(
                            color1: ds.cuteLavender.opacity(0.4),
                            color2: ds.cuteButter.opacity(0.4)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: ds.cardRadius, style: .continuous))
                    }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: ds.cardRadius, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .foregroundColor(ds.fg.opacity(0.3))
                )
                .shadow(color: ds.fg.opacity(0.10), radius: 0, x: 0, y: 2)
        } else {
            TrackpadSurface(vm: vm)
        }
    }

    // MARK: - Type bar

    private var typeBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                Text(vm.typeBuffer.isEmpty
                     ? (ds.cuteMode ? "type here ✿" : "Type here…")
                     : vm.typeBuffer)
                    .font(ds.cuteMode
                          ? .system(size: 14, design: .serif).italic()
                          : .system(size: 14, weight: .regular, design: .monospaced))
                    .foregroundColor(vm.typeBuffer.isEmpty ? ds.fg3 : ds.fg)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 36)

            if !vm.typeBuffer.isEmpty {
                Button(action: { vm.clearBuffer() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                }
                .accessibilityLabel("Clear typed text")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(ds.surface)
        .clipShape(RoundedRectangle(cornerRadius: ds.cuteMode ? 18 : ds.chipRadius + 2, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ds.cuteMode ? 18 : ds.chipRadius + 2, style: .continuous)
                .stroke(ds.cuteMode ? ds.fg.opacity(0.3) : ds.hairline,
                        style: ds.cuteMode
                               ? StrokeStyle(lineWidth: 2, dash: [5, 3])
                               : StrokeStyle(lineWidth: 0.5))
        )
        .shadow(color: ds.cuteMode ? ds.fg.opacity(0.08) : .clear, radius: 0, x: 0, y: 2)
    }
}
