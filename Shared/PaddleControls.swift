import Apple2Kit
import SwiftUI

/// The bars that set how the joystick steers the paddles
/// (`Apple2.paddleSettings`), the same in all three apps: each a position
/// 0-1 along its bar, and the value it stands for as text.
enum PaddleControl: CaseIterable {
    case speed, acceleration, rampUp, range

    var title: String {
        switch self {
        case .speed: "Speed"
        case .acceleration: "Acceleration"
        case .rampUp: "Ramp-Up"
        case .range: "Range"
        }
    }

    var systemImage: String {
        switch self {
        case .speed: "gauge.with.dots.needle.67percent"
        case .acceleration: "point.topleft.down.to.point.bottomright.curvepath"
        case .rampUp: "timer"
        case .range: "arrow.left.and.right"
        }
    }

    var help: String {
        switch self {
        case .speed: "The paddles' speed with the stick all the way over, in steps a second (255 all the way across). "
            + "Galaxian's ship keeps up with 20."
        case .acceleration: "How soon that speed comes as the stick moves over: "
            + "high: fast early; 50%: evenly; low: slow until near the end."
        case .rampUp: "The time to get up to speed, for a d-pad or the remote, which are always all the way over."
        case .range: "How far the paddles go, the same to both sides of the middle; 100%: 0 to 255. "
            + "At 49% Galaxian's ship turns back at once at the screen's right edge."
        }
    }

    /// Paddle steps a second at the ends of the speed's bar; between them
    /// each part of the bar multiplies it, for a fine setting of slow ones.
    private static let speeds: ClosedRange<Double> = 10 ... 300
    /// The longest ramp-up, in seconds.
    private static let longest = 2.0
    /// The smallest range: at 0 the paddles couldn't move.
    private static let narrowest = 0.1

    func text(_ settings: PaddleSettings) -> String {
        switch self {
        case .speed: "\(Int(settings.fastest.rounded()))/s"
        case .acceleration: "\(Int((settings.acceleration * 100).rounded()))%"
        case .rampUp: settings.rampUp == 0 ? "Off" : String(format: "%.2f s", settings.rampUp)
        case .range: "\(Int((settings.range * 100).rounded()))%"
        }
    }

    /// Where `settings` is on the bar, 0-1.
    func position(_ settings: PaddleSettings) -> Double {
        switch self {
        case .speed: log(Double(settings.fastest) / Self.speeds.lowerBound) / log(Self.speeds.upperBound / Self.speeds.lowerBound)
        case .acceleration: Double(settings.acceleration)
        case .rampUp: Double(settings.rampUp) / Self.longest
        case .range: Double(settings.range)
        }
    }

    /// `settings` with the bar at `position`: whole steps a second, whole
    /// percents, twentieths of a second.
    func set(_ position: Double, in settings: inout PaddleSettings) {
        let position = min(max(position, 0), 1)
        switch self {
        case .speed:
            settings.fastest = Float((Self.speeds.lowerBound * pow(Self.speeds.upperBound / Self.speeds.lowerBound, position)).rounded())
        case .acceleration: settings.acceleration = Float((position * 100).rounded() / 100)
        case .rampUp: settings.rampUp = Float((position * Self.longest * 20).rounded() / 20)
        case .range: settings.range = Float((max(position, Self.narrowest) * 100).rounded() / 100)
        }
    }
}

extension Apple2 {
    /// `control`'s bar, kept for the next launch.
    func savedPaddle(_ control: PaddleControl) -> Binding<Double> {
        Binding { control.position(self.paddleSettings) } set: { control.set($0, in: &self.savedPaddleSettings) }
    }
}
