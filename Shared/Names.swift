import Apple2Kit

extension Screen.Style {
    /// The name in the menus (the raw value is what's saved).
    var menuName: String {
        switch self {
        case .color: "Color"
        case .filled: "Filled"
        case .monochrome: "Mono"
        }
    }
}
