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
            ReaderWindow(services: services)
                .environment(services.settings)
        }
        .commands { ReaderCommands() }
        #if os(macOS)
        .defaultSize(width: 1200, height: 800)
        #endif

        #if os(macOS)
        Settings {
            SettingsView()
                .environment(services.settings)
        }
        #endif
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
