import Apple2Kit
import SwiftUI

extension Apple2 {
    /// The key in the user defaults for whether the joystick's or paddles'
    /// positions show (`PaddlePositions`): on until switched off in the Joystick menus.
    static let showsPaddlesKey = "ShowsPaddles"

    /// The joystick is in and steers the paddles.
    var steersPaddles: Bool { joystick && joystickMode == .paddles }
}

/// Where the joystick (X and Y) or the paddles it steers (P0 and P1) are: a
/// bar each for paddle 0 (left and right) and paddle 1 (up and down), its
/// ends those of their range, and the value a program reads.  A view of its
/// own, so that only it is redrawn as they move.
struct PaddlePositions: View {
    let apple: Apple2
    /// One under the other, each value over its bar, as wide as there is
    /// room; else side by side.
    var stacked = false
    var showsValues = true

    var body: some View {
        if let position = apple.joystickPosition {
            if stacked {
                VStack(spacing: 8) {
                    stackedPaddle(apple.steersPaddles ? "P0" : "X", position.x)
                    stackedPaddle(apple.steersPaddles ? "P1" : "Y", position.y)
                }
            } else {
                HStack(spacing: 12) {
                    paddle(apple.steersPaddles ? "P0" : "X", position.x)
                    paddle(apple.steersPaddles ? "P1" : "Y", position.y)
                }
            }
        }
    }

    private func paddle(_ name: String, _ value: UInt8) -> some View {
        HStack(spacing: 5) {
            Text(name).bold()
            bar(value).frame(width: 60)
            if showsValues {
                // as wide as the widest, so that nothing moves
                Text("255").hidden()
                    .overlay(alignment: .trailing) { Text("\(value)").foregroundStyle(.secondary) }
            }
        }
        .monospacedDigit()
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(value)")
    }

    private func stackedPaddle(_ name: String, _ value: UInt8) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(name).bold()
                Spacer(minLength: 0)
                Text("\(value)").foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .lineLimit(1)
            bar(value)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(value)")
    }

    private func bar(_ value: UInt8) -> some View {
        // the range is only for steered paddles: a joystick goes all the way
        let bounds = apple.steersPaddles ? apple.paddleSettings.bounds : 0 ... 255
        let part = (Float(value) - bounds.lowerBound) / (bounds.upperBound - bounds.lowerBound)
        return PaddleBar(position: Double(min(max(part, 0), 1)))
    }
}

/// A thin track with the paddle on it at `position`, 0-1.
private struct PaddleBar: View {
    let position: Double

    #if os(tvOS)
    private static let height: CGFloat = 18, paddle: CGFloat = 10
    #else
    private static let height: CGFloat = 10, paddle: CGFloat = 5
    #endif

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.4)).frame(height: Self.height * 0.3)
                Capsule().fill(.primary)
                    .frame(width: Self.paddle, height: Self.height)
                    .offset(x: (geometry.size.width - Self.paddle) * position)
            }
        }
        .frame(height: Self.height)
    }
}

#Preview {
    PaddlePositions(apple: .preview()).padding()
}
