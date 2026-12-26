import Foundation
import WebKit

/// Decides where the links of an article lead.
@MainActor
final class LinkPolicy: WebPage.NavigationDeciding {
    enum Destination: Hashable {
        case samePage
        /// Another app, for example for a mail address.
        case elsewhere
        case nowhere
    }

    weak var webPage: WebPage?
    var openElsewhere: (URL) -> Void = { _ in }
    private let webSchemes: Set<String>

    /// - Parameter story: The address of the story itself. It is always tried, so that WebKit can tell what is wrong with it.
    init(story: URL) {
        webSchemes = ["https", "http", "about", "blob", "data", story.scheme?.lowercased() ?? ""]
    }

    /// - Parameter isTapped: Whether the reader followed the link, and not a script of the page.
    func destination(of url: URL?, isTapped: Bool) -> Destination {
        guard let scheme = url?.scheme?.lowercased() else { return .nowhere }
        guard !webSchemes.contains(scheme) else { return .samePage }
        return isTapped ? .elsewhere : .nowhere
    }

    func decidePolicy(
        for action: WebPage.NavigationAction,
        preferences: inout WebPage.NavigationPreferences
    ) async -> WKNavigationActionPolicy {
        let url = action.request.url
        switch destination(of: url, isTapped: action.navigationType == .linkActivated && action.isByReader) {
        case .samePage where action.target == nil:
            // The link asks for a new window. There is only this one. An advertisement in a frame does not get it.
            if action.source.isMainFrame || action.isByReader { webPage?.load(action.request) }
            return .cancel
        case .samePage:
            return .allow
        case .elsewhere:
            url.map(openElsewhere)
            return .cancel
        case .nowhere:
            return .cancel
        }
    }

    func decidePolicy(for response: WebPage.NavigationResponse) async -> WKNavigationResponsePolicy {
        guard !response.canShowMimeType else { return .allow }
        // A file to download. One that only a frame inside the page asks for is ignored.
        if let url = response.response.url, url == webPage?.url { openElsewhere(url) }
        return .cancel
    }
}

extension WebPage.NavigationAction {
    /// Whether it comes from a tap or a click. WebKit reports a click by a script in the same way, but without a button.
    fileprivate var isByReader: Bool {
        #if os(macOS)
        buttonNumber != 0
        #else
        !buttonNumber.isEmpty
        #endif
    }
}
