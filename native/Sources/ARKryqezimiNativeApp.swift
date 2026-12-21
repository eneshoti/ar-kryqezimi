// ======================================================================
// ARKryqezimiNativeApp.swift
// Pika e nisjes së aplikacionit.
// - `ARKryqezimiNativeApp` hap ekranin kryesor (ContentView).
// - `AppDelegate` kyç orientimin: portret për mësimet, horizontal për simulatorin.
// ======================================================================

import SwiftUI
import UIKit

/// Lets one screen (the driving simulator) turn the app to landscape while everything else stays portrait.
final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AppDelegate.orientationLock
    }

    /// Switches the allowed orientation and asks the window to rotate now.
    static func lock(_ mask: UIInterfaceOrientationMask, rotateTo orientation: UIInterfaceOrientationMask) {
        orientationLock = mask
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientation)) { _ in }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }
}

@main
struct ARKryqezimiNativeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
