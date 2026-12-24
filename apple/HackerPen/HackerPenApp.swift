import HackerPenKit
import SwiftUI

@main
struct HackerPenApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    #endif
    @State private var services = makeServices()

    var body: some Scene {
        WindowGroup {
            SettingsView()
                .environment(services.settings)
                .tint(.brand)
        }
    }

    private static func makeServices() -> Services {
        #if DEBUG
        if FixtureTransport.isRequested { return .fixtures() }
        #endif
        return Services(
            transport: URLSessionTransport(),
            secrets: KeychainStore(service: "dev.suica.hackerPen.api-keys"),
            defaults: .standard
        )
    }
}

#if os(macOS)
private final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // There is no light look yet. On iOS, Info.plist says so, but macOS has no key for it.
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif
