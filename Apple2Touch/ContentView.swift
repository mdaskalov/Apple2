import Apple2Kit
import SwiftUI
import UniformTypeIdentifiers

/// The screen: the Apple's, as big as the room left (by the keyboard too)
/// lets it be, with nothing around it but the Machine menu's button over
/// its top right corner: the drives and every control are in the menu.
/// A disk image dropped on the screen boots in drive 1.  The screen's
/// size: `ScreenScaler`.
struct ContentView: View {
    @Bindable var apple: Apple2
    let scaler: ScreenScaler
    @AppStorage("ScreenStyle") private var style = Screen.Style.color
    @State private var dropTargeted = false

    var body: some View {
        screen
            .overlay(alignment: .topTrailing) { MachineMenu(model: apple).padding(6) }
            .background(Color.black.ignoresSafeArea())
            .statusBarHidden()
            .fileDialogs(model: apple)
    }

    /// The Apple's screen, the message bar over it.  A scale the area hasn't
    /// room for gives way (`ScreenScaler`).
    private var screen: some View {
        Apple2View(apple, style: style, scale: scaler.scale == .any ? nil : CGFloat(scaler.scale.rawValue))
            .frame(minWidth: 280, maxWidth: .infinity, minHeight: 192, maxHeight: .infinity)
            .background(.black)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { scaler.areaChanged(to: $0) }
            .overlay {
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.tint, lineWidth: 4).padding(4)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                apple.insert(url, drive: 0, boot: true)
                return true
            } isTargeted: { dropTargeted = $0 }
            .overlay(alignment: .bottom) { MessageBar(apple: apple) }
            .animation(.easeInOut(duration: 0.2), value: apple.message)
    }
}
