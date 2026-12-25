import SwiftUI
import UIKit

/// A setting on a bar, as a menu row (tvOS has no `Slider`): its title and
/// its value as `text`, the bar under them, the icon to their left (in the
/// other rows' icon column).  While it has the focus, left
/// and right on the remote (or a keyboard's or a gamepad's arrows) move it
/// a step – held, on and on – and a swipe across the remote's touch surface
/// drags it, one sweep the whole bar.  Up and down go to the other rows.
struct MenuSlider: View {
    let title: String
    let systemImage: String
    /// 0-1.
    @Binding var value: Double
    let text: String

    var body: some View {
        Button {} label: {
            Label {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 20) {
                        Text(title)
                        Spacer(minLength: 0)
                        Text(text)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .lineLimit(1)
                    MenuBar(value: value)
                        .frame(height: 10)
                        .padding(.bottom, 5)
                }
                // Takes the height of the title alone, so the row is as high
                // as the others: the bar's 20 points (5 + 10 + 5) go half
                // above and half below, into the row's own margins.
                .padding(.vertical, -10)
            } icon: {
                Image(systemName: systemImage)
            }
            .background { MenuSliderInput(value: $value).frame(width: 1, height: 1) }
        }
        .accessibilityValue(text)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(value + MenuSliderInput.step, 1)
            case .decrement: value = max(value - MenuSliderInput.step, 0)
            @unknown default: break
            }
        }
    }
}

/// The bar, filled up to `value`, in the row's color (dark on the focused
/// row's white); higher while the row has the focus: it can be moved.
private struct MenuBar: View {
    @Environment(\.isFocused) private var focused
    let value: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle().opacity(0.25)
                Rectangle().frame(width: geometry.size.width * min(max(value, 0), 1))
            }
        }
        .clipShape(Capsule())
        .scaleEffect(y: focused ? 1 : 0.6)
        .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// Left and right for the row that has the focus: gesture recognizers on
/// the window (the remote's presses and touches go to the focused view, not
/// to one in it), on only while the row is focused and enabled.  Not
/// `onMoveCommand`: it would take up and down too, and hold the focus in
/// the row.
private struct MenuSliderInput: UIViewRepresentable {
    /// What a press moves it.
    static let step = 0.025

    @Environment(\.isFocused) private var focused
    @Environment(\.isEnabled) private var enabled
    @Binding var value: Double

    func makeUIView(context: Context) -> InputView { InputView() }

    func updateUIView(_ view: InputView, context: Context) {
        let value = $value
        view.get = { value.wrappedValue }
        view.set = { value.wrappedValue = $0 }
        view.isOn = focused && enabled
    }

    static func dismantleUIView(_ view: InputView, coordinator: ()) { view.detach() }

    final class InputView: UIView, UIGestureRecognizerDelegate {
        var get: () -> Double = { 0 }
        var set: (Double) -> Void = { _ in }
        /// Off mid-gesture, the recognizers cancel it.
        var isOn = false {
            didSet { if isOn != oldValue { recognizers.forEach { $0.isEnabled = isOn } } }
        }

        /// Points of a pan across the whole touch surface: the screen's width.
        private static let sweep = 1920.0
        /// How far a pan goes before it is one to the side, or up or down.
        private static let threshold = 12.0

        private var recognizers: [UIGestureRecognizer] = []
        private var left: UIGestureRecognizer?
        /// The arrow held: a step again and again.
        private var repeating: Timer?
        /// The value a pan to the side started from; nil: none.
        private var origin: Double?
        /// The pan went up or down: to another row.
        private var vertical = false

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            let left = press(.leftArrow)
            let pan = UIPanGestureRecognizer(target: self, action: #selector(panned))
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
            recognizers = [left, press(.rightArrow), pan]
            self.left = left
            for recognizer in recognizers {
                recognizer.cancelsTouchesInView = false
                recognizer.delegate = self
                recognizer.isEnabled = false
            }
        }

        required init?(coder: NSCoder) { fatalError("not from a nib") }

        private func press(_ type: UIPress.PressType) -> UIGestureRecognizer {
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(pressed))
            recognizer.minimumPressDuration = 0
            recognizer.allowedPressTypes = [NSNumber(value: type.rawValue)]
            return recognizer
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            if let window { recognizers.forEach(window.addGestureRecognizer) }
        }

        func detach() {
            repeating?.invalidate()
            repeating = nil
            recognizers.forEach { $0.view?.removeGestureRecognizer($0) }
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        private func move(to value: Double) { set(min(max(value, 0), 1)) }

        @objc private func pressed(_ recognizer: UIGestureRecognizer) {
            switch recognizer.state {
            case .began:
                let step = recognizer === left ? -MenuSliderInput.step : MenuSliderInput.step
                move(to: get() + step)
                repeating?.invalidate()
                let timer = Timer(fire: .now + 0.4, interval: 0.08, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.move(to: self.get() + step)
                    }
                }
                RunLoop.main.add(timer, forMode: .common)
                repeating = timer
            case .ended, .cancelled, .failed:
                repeating?.invalidate()
                repeating = nil
            default: break
            }
        }

        @objc private func panned(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .began:
                origin = nil
                vertical = false
            case .changed:
                let way = pan.translation(in: pan.view)
                if origin == nil, !vertical, max(abs(way.x), abs(way.y)) > Self.threshold {
                    if abs(way.x) > abs(way.y) { origin = get() } else { vertical = true }
                }
                if let origin { move(to: origin + way.x / Self.sweep) }
            default: origin = nil
            }
        }
    }
}
