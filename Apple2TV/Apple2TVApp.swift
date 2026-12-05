import Apple2Kit
import SwiftUI

/// Apple2 on the Apple TV: the Apple's screen, and a menu that the
/// remote's Back (Menu) button brings up.  The disks are sent from the
/// Mac, iPhone or iPad over the local network (`ImageLibrary`).  The
/// machine runs on from where it was if tvOS ended the app in the
/// background; any other launch starts afresh (`SavedSession`).
@main
struct Apple2TVApp: App {
    @State private var model = Apple2.saved()
    @State private var library = ImageLibrary()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model, library: library)
                .modifier(SavedSession(apple: model))
        }
    }
}
