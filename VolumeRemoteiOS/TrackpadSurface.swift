import SwiftUI
import UIKit

private final class _TrackpadView: UIView {

    var onBegan:     ((CGPoint) -> Void)?
    var onMoved:     ((_ dx: Float, _ dy: Float, _ curLoc: CGPoint) -> Void)?
    var onEnded:     ((_ elapsed: TimeInterval, _ totalDist: CGFloat) -> Void)?
    var onCancelled: (() -> Void)?
    var onScroll:    ((CGFloat) -> Void)?

    private var scrollGR: UIPanGestureRecognizer!
    private var startTime: Date = .now
    private var lastLoc:   CGPoint = .zero
    private var totalDist: CGFloat = 0
    private var tracking  = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleScroll(_:)))
        pan.minimumNumberOfTouches = 2
        pan.maximumNumberOfTouches = 2
        pan.delaysTouchesBegan     = false
        pan.cancelsTouchesInView   = false
        pan.addTarget(self, action: #selector(panBegan(_:)))
        addGestureRecognizer(pan)
        scrollGR = pan
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func handleScroll(_ gr: UIPanGestureRecognizer) {
        guard gr.state == .changed else { return }
        let d = gr.translation(in: self).y
        onScroll?(d)
        gr.setTranslation(.zero, in: self)
    }

    @objc private func panBegan(_ gr: UIPanGestureRecognizer) {
        guard gr.state == .began else { return }
        tracking = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let totalActive = event?.allTouches?.count ?? 0
        guard touches.count == 1,
              totalActive == 1,
              scrollGR.state != .began, scrollGR.state != .changed,
              let t = touches.first else {
            if totalActive > 1 {
                tracking = false
                onCancelled?()
            }
            return
        }
        let loc   = t.location(in: self)
        lastLoc   = loc
        startTime = .now
        totalDist = 0
        tracking  = true
        onBegan?(loc)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard tracking,
              scrollGR.state != .began, scrollGR.state != .changed,
              let t = touches.first else { return }

        let samples = event?.coalescedTouches(for: t) ?? [t]
        var last = lastLoc
        var accDx: Float = 0
        var accDy: Float = 0
        for s in samples {
            let loc = s.location(in: self)
            let dx  = Float(loc.x - last.x)
            let dy  = Float(loc.y - last.y)
            last = loc
            let dist = abs(dx) + abs(dy)
            if dist > 0.2 {
                totalDist += CGFloat(dist)
                accDx += dx
                accDy += dy
            }
        }
        if accDx != 0 || accDy != 0 { onMoved?(accDx, accDy, last) }
        lastLoc = last
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard tracking else { return }
        tracking = false
        let elapsed = Date.now.timeIntervalSince(startTime)
        onEnded?(elapsed, totalDist)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard tracking else { return }
        tracking = false
        onCancelled?()
    }
}

private struct TrackpadInputView: UIViewRepresentable {
    let vm: TrackpadViewModel

    func makeUIView(context: Context) -> _TrackpadView {
        let v = _TrackpadView()
        wire(v)
        return v
    }

    func updateUIView(_ uiView: _TrackpadView, context: Context) {}

    private func wire(_ v: _TrackpadView) {
        v.onBegan = { [weak vm] loc in
            vm?.dotPosition = loc
            vm?.dotVisible  = true
            vm?.statusLabel = "Tracking"
        }
        v.onMoved = { [weak vm] dx, dy, loc in
            vm?.cursorSendSync?(dx * 5.5, dy * 5.5)
            vm?.dotPosition = loc
        }
        v.onEnded = { [weak vm] elapsed, dist in
            if dist < 8 {
                if elapsed < 0.28 {
                    vm?.leftClick()
                } else {
                    vm?.rightClick()
                }
                vm?.cursorIdle()
            } else {
                vm?.cursorIdle()
            }
        }
        v.onCancelled = { [weak vm] in vm?.cursorIdle() }
        v.onScroll    = { [weak vm] delta in vm?.scroll(dy: Float(-delta) * 6.0) }
    }
}

struct TrackpadSurface: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: TrackpadViewModel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: ds.cardRadius)
                .fill(ds.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: ds.cardRadius)
                        .stroke(ds.hairline, lineWidth: 0.5)
                )

            VStack {
                Spacer()
                HStack {
                    Label("Two fingers to scroll", systemImage: "arrow.up.and.down")
                        .font(.system(size: ds.labelSize, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                    Spacer()
                    Label("Long press = right click", systemImage: "cursorarrow.click.2")
                        .font(.system(size: ds.labelSize, design: ds.fontDesign))
                        .foregroundColor(ds.fg3)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            .opacity(vm.dotVisible ? 0 : 1)
            .animation(.easeInOut(duration: 0.3), value: vm.dotVisible)

            if vm.dotVisible {
                Circle()
                    .fill(ds.accent)
                    .frame(width: 14, height: 14)
                    .shadow(color: ds.accent.opacity(0.6), radius: 10)
                    .position(vm.dotPosition)
                    .allowsHitTesting(false)
            }

            TrackpadInputView(vm: vm)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Trackpad")
                .accessibilityHint("Drag to move the Mac cursor; two fingers to scroll; long press for right click")
                .accessibilityAddTraits(.allowsDirectInteraction)
        }
        .contentShape(Rectangle())
    }
}
