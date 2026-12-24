import Foundation
import WebKit

/// Downloads a page that only exists without encryption. App Transport Security allows that in web views alone.
@MainActor
final class InsecurePage: WebPage.NavigationDeciding {
    private var response: HTTPURLResponse?

    static func load(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let page = InsecurePage()
        var configuration = WebPage.Configuration()
        // Like every other request of the app, this one has no cookies. Scripts would add nothing but time.
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultNavigationPreferences.allowsContentJavaScript = false
        if let rules = try? await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "InsecurePage", encodedContentRuleList: nothingButThePage
        ) {
            configuration.userContentController.add(rules)
        }
        let webPage = WebPage(configuration: configuration, navigationDecider: page)
        do {
            for try await _ in webPage.load(request) {}
            // A page that has moved leads on only after it has arrived itself.
            repeat { try await Task.sleep(for: .milliseconds(100)) } while webPage.isLoading
        } catch {
            if let response = page.response, !response.isText { return (Data(), response) }
            if case WebPage.NavigationError.failedProvisionalNavigation(let cause) = error { throw cause }
            throw error
        }

        guard
            let original = page.response, let url = original.url,
            let html = try await webPage.callJavaScript("return document.documentElement.outerHTML") as? String,
            let response = HTTPURLResponse(
                url: url,
                statusCode: original.statusCode,
                httpVersion: nil,
                // WebKit makes HTML of everything, even of plain text.
                headerFields: ["Content-Type": "text/html; charset=utf-8"]
            )
        else { throw RequestFailure.unexpectedResponse }
        return (Data(html.utf8), response)
    }

    func decidePolicy(for response: WebPage.NavigationResponse) async -> WKNavigationResponsePolicy {
        // The first one is for the page itself. Another one follows when the page leads on to a different address.
        guard self.response == nil else { return .allow }
        self.response = response.response as? HTTPURLResponse
        return self.response?.isText == false ? .cancel : .allow
    }

    /// The text needs no pictures, style sheets or frames, and one that never arrives would keep the page waiting forever.
    private static let nothingButThePage = """
        [
            {"trigger": {"url-filter": ".*"}, "action": {"type": "block"}},
            {
                "trigger": {"url-filter": ".*", "resource-type": ["document"], "load-context": ["top-frame"]},
                "action": {"type": "ignore-previous-rules"}
            }
        ]
        """
}
