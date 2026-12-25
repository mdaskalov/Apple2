import Apple2Kit
import SwiftUI

/// Apple2 on the iPhone and iPad: the Apple's screen with its controls
/// in a menu over its corner, the menus as the iPad's ⌘ menu.  Its ROMs and
/// disks can come from the app's folder in the Files app (`DocumentsFolder`).
/// The machine runs on from where it was if iOS ended the app in the
/// background; any other launch starts afresh (`SavedSession`).
@main
struct Apple2TouchApp: App {
    @State private var model = Apple2.saved(roms: DocumentsFolder.romSource())
    @State private var scaler = ScreenScaler()

    var body: some Scene {
        WindowGroup {
            ContentView(apple: model, scaler: scaler)
                .modifier(SavedSession(apple: model))
                .onOpenURL { model.insert($0, drive: 0, boot: true) }
        }
        .commands {
            EmulatorCommands(model: model, scaler: scaler) {
                Picker("Volume", selection: $model.savedVolume) {
                    ForEach([0.25, 0.5, 0.75, 1.0], id: \.self) { Text("\(Int($0 * 100))%").tag($0) }
                }
                .disabled(!model.sound)
            } paddles: {
                // no sliders in this menu: they are in the Machine sheet
            }
        }
    }
}
