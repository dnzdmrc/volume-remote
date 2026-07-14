import SwiftUI
import VolumeRemoteShared

struct AppNavigatorCard: View {
    @Environment(AppTheme.self) var ds
    let apps: [RunningApp]
    @Binding var selectedIndex: Int
    let onActivate: () -> Void

    private var safeIndex: Int {
        apps.isEmpty ? 0 : ((selectedIndex % apps.count) + apps.count) % apps.count
    }
    private var current: RunningApp? {
        apps.indices.contains(safeIndex) ? apps[safeIndex] : nil
    }

    var body: some View {
        VStack(spacing: 10) {
            heroRow
            activateButton
        }
        .padding(ds.cardPadding)
        .background(ds.surface)
        .cornerRadius(ds.panelRadius)
        .overlay(RoundedRectangle(cornerRadius: ds.panelRadius).stroke(ds.hairline, lineWidth: 0.5))
    }

    private var heroRow: some View {
        HStack(spacing: 0) {
            arrowButton(symbol: "chevron.left") { step(-1) }

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    if current?.isActive == true {
                        Circle().fill(ds.good).frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                    }
                    Text(current?.name ?? "—")
                        .font(.system(size: 28, weight: .semibold, design: ds.fontDesign))
                        .foregroundColor(ds.fg)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                }
                Text(apps.isEmpty ? " " : "\(safeIndex + 1) of \(apps.count)")
                    .font(.system(size: ds.labelSize, design: ds.fontDesign))
                    .foregroundColor(ds.fg3)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 96)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { v in step(v.translation.width < 0 ? 1 : -1) }
            )

            arrowButton(symbol: "chevron.right") { step(1) }
        }
    }

    private func arrowButton(symbol: String, action: @escaping () -> Void) -> some View {
        let isPrev = symbol == "chevron.left"
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .regular, design: ds.fontDesign))
                .foregroundColor(apps.isEmpty ? ds.fg3 : ds.accent)
                .frame(width: 56, height: 96)
                .contentShape(Rectangle())
        }
        .disabled(apps.isEmpty)
        .accessibilityLabel(isPrev ? "Previous app" : "Next app")
    }

    private var activateButton: some View {
        Button(action: onActivate) {
            Text(apps.isEmpty ? "No apps" : "Open \(current?.name ?? "")")
                .font(.system(size: ds.bodySize, weight: .semibold, design: ds.fontDesign))
                .foregroundColor(ds.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(ds.accent2)
                .cornerRadius(ds.buttonRadius)
        }
        .disabled(apps.isEmpty)
    }

    private func step(_ delta: Int) {
        guard !apps.isEmpty else { return }
        selectedIndex = ((safeIndex + delta) % apps.count + apps.count) % apps.count
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

struct AppPillRail: View {
    @Environment(AppTheme.self) var ds
    let apps: [RunningApp]
    @Binding var selectedIndex: Int

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(apps.enumerated()), id: \.element.id) { idx, app in
                        Button {
                            selectedIndex = idx
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            HStack(spacing: 5) {
                                if app.isActive {
                                    Circle().fill(ds.good).frame(width: 5, height: 5)
                                        .accessibilityHidden(true)
                                }
                                Text(app.name)
                                    .font(.system(size: ds.labelSize, weight: idx == selectedIndex ? .semibold : .regular, design: ds.fontDesign))
                                    .foregroundColor(idx == selectedIndex ? ds.accent : ds.fg)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(ds.surface)
                            .cornerRadius(ds.chipRadius)
                            .overlay(
                                RoundedRectangle(cornerRadius: ds.chipRadius)
                                    .stroke(
                                        idx == selectedIndex ? ds.accent.opacity(0.5) : ds.hairline,
                                        lineWidth: idx == selectedIndex ? 1 : 0.5
                                    )
                            )
                        }
                        .accessibilityLabel(app.name)
                        .accessibilityAddTraits(idx == selectedIndex ? .isSelected : [])
                        .id(idx)
                    }
                }
                .padding(.horizontal, 2)
            }
            .frame(height: 32)
            .onChange(of: selectedIndex) { _, new in
                withAnimation { proxy.scrollTo(new, anchor: .center) }
            }
        }
    }
}
