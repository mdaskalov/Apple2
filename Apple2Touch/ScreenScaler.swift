import Observation
import SwiftUI

/// The screen's scale (kept for the next launch). There's no window to
/// fit: a scale the screen's area hasn't room for (rotating the phone)
/// makes it `.any`.  ContentView reports the area.
@Observable
final class ScreenScaler {
    private(set) var scale = ScreenScale.saved {
        didSet { scale.save() }
    }
    /// The scales the screen's area has room for (`.any` always).
    private(set) var roomFor = Set(ScreenScale.allCases)

    func set(_ scale: ScreenScale) {
        guard roomFor.contains(scale), scale != self.scale else { return }
        self.scale = scale
    }

    /// The screen's area is `size` points now.
    func areaChanged(to size: CGSize) {
        let room = Set(ScreenScale.allCases.filter { scale in
            guard let need = scale.size else { return true }
            return need.width <= size.width + 0.5 && need.height <= size.height + 0.5
        })
        if room != roomFor { roomFor = room }
        if !room.contains(scale) { scale = .any }
    }
}
