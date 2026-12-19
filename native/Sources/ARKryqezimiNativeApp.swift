import SwiftUI

@main
struct ARKryqezimiNativeApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        CrashTrail.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: CrashTrail.markClean()
            case .active: CrashTrail.mark("Aktiv")
            default: break
            }
        }
    }
}
