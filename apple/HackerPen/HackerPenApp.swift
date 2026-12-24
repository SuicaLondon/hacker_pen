import HackerPenKit
import SwiftUI

@main
struct HackerPenApp: App {
    @State private var services = Services(
        transport: URLSessionTransport(),
        secrets: KeychainStore(service: "dev.suica.hackerPen.api-keys"),
        defaults: .standard
    )

    var body: some Scene {
        WindowGroup {
            StoryList(reader: Reader(services: services))
        }
    }
}

private struct StoryList: View {
    @State var reader: Reader

    var body: some View {
        let store = reader.store(for: .top)
        List(store.stories) { story in
            Text(verbatim: story.title ?? "")
        }
        .task { await store.load() }
    }
}
