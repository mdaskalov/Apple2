#if !os(macOS)
import Apple2Kit
import SwiftUI

/// The iPhone, iPad and Apple TV apps' launch: running on from where the
/// machine was only if the system ended the app in the background (to free
/// memory) and brings its scene back; any other launch – the user closed
/// the app in the app switcher, it was ended in the foreground – starts
/// afresh: no disks in, the shell's history gone (the shell's mounted
/// disks go at every launch: `AppleShell.cleanUpVolumes`).
///
/// What tells them apart is the scene's `session`, kept in its
/// `SceneStorage`, which the system keeps for a scene it ended and drops for
/// one the user closed.  Going to the background the machine is kept for
/// that session (`Apple2.saveState`); back in the foreground the kept one
/// goes (`Apple2.discardState`).
struct SavedSession: ViewModifier {
    let apple: Apple2
    @SceneStorage("Session") private var session = ""
    @Environment(\.scenePhase) private var phase
    /// Once a launch: an iPad's second window is no new launch.
    private static var launched = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !Self.launched else { return }
                Self.launched = true
                if !apple.restoreState(session: session) {
                    Shell.shared.clearHistory()
                }
                if session.isEmpty { session = UUID().uuidString }
            }
            .onChange(of: phase) {
                switch phase {
                case .background: apple.saveState(session: session)
                case .active: Apple2.discardState()
                default: break
                }
            }
    }
}
#endif
