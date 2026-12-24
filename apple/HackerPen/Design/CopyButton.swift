import SwiftUI

/// Copies a long text at once. By itself, the system copies only one paragraph at a time.
struct CopyButton: View {
    let title: LocalizedStringKey
    let text: String
    @State private var isCopied = false

    var body: some View {
        Button {
            copy()
            isCopied = true
        } label: {
            Label(isCopied ? "Copied" : title, systemImage: isCopied ? "checkmark" : "doc.on.doc")
        }
        .contentButtonStyle()
        .task(id: isCopied) {
            guard isCopied, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            isCopied = false
        }
    }

    private func copy() {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
