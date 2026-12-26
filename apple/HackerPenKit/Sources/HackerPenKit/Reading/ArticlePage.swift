public import Foundation
public import Observation
public import WebKit

/// The web page that a story links to.
///
/// It belongs to the article and not to a view, so it is still there when the reader comes back to the article.
@MainActor
@Observable
public final class ArticlePage {
    public enum Failure: Hashable, Sendable {
        /// With the explanation that the system gives.
        case notLoaded(String)
        /// The same for a link. The page that it was on is still there behind the failure.
        case linkNotLoaded(String)
        /// The story is a file, or leads to another app.
        case notWebPage
        /// WebKit keeps stopping the page, for example because it needs too much memory.
        case stopped
    }

    private static let maximumRestartsPerMinute = 2

    public let webPage: WebPage
    /// Why there is no page to show. `nil` while it loads.
    public private(set) var failure: Failure?
    /// Whether there is anything to see yet. Before that, WebKit draws a white area.
    public fileprivate(set) var hasContent = false

    /// The address that was opened last, whether it worked or not.
    @ObservationIgnored private var latestURL: URL
    private let links: LinkPolicy
    /// When WebKit stopped the page during the last minute.
    @ObservationIgnored private var restarts: [ContinuousClock.Instant] = []
    /// Whether WebKit stopped the page while nobody could see it.
    @ObservationIgnored private var needsReload = false
    @ObservationIgnored private var observation: Task<Void, Never>?

    /// Starts to load the page.
    init(url: URL, configuration: WebPage.Configuration = .init()) {
        var configuration = configuration
        configuration.defaultNavigationPreferences.preferredHTTPSNavigationPolicy = .automaticFallbackToHTTP
        configuration.userContentController.addUserScript(Self.windowsOpenHere)
        configuration.userContentController.addUserScript(Self.reportsPaint)
        let paintHandler = PaintHandler()
        configuration.userContentController.add(paintHandler, contentWorld: .defaultClient, name: "paint")
        latestURL = url
        links = LinkPolicy(story: url)
        webPage = WebPage(configuration: configuration, navigationDecider: links)
        links.webPage = webPage
        paintHandler.page = self
        observe()
        webPage.load(url)
    }

    deinit {
        observation?.cancel()
    }

    // MARK: Moving between views

    /// The view that shows the page now.
    ///
    /// WebKit stops the app when two views show the same page. While one view takes the place of another, both exist for a
    /// moment, so the new one has to wait until the old one is gone.
    public private(set) var currentView: UUID?
    @ObservationIgnored private var waitingViews: [UUID] = []

    /// Gives the page to a view, now or as soon as it is free.
    public func show(in view: UUID) {
        guard view != currentView, !waitingViews.contains(view) else { return }
        waitingViews.append(view)
        if currentView == nil { showInNextView() }
    }

    /// Tells that a view no longer exists.
    public func remove(from view: UUID) {
        waitingViews.removeAll { $0 == view }
        guard view == currentView else { return }
        currentView = nil
        showInNextView()
    }

    private func showInNextView() {
        guard !waitingViews.isEmpty else { return }
        currentView = waitingViews.removeFirst()
        if needsReload { restart() } else { returnToPlace() }
    }

    /// Whether the page is on its way to the place where the reader left it.
    @ObservationIgnored public private(set) var isReturning = false

    private func returnToPlace() {
        isReturning = true
        Task {
            _ = try? await webPage.callJavaScript(Self.returnsToPlace, contentWorld: .defaultClient)
            isReturning = false
        }
    }

    // MARK: Loading

    /// Called with links that a web page cannot follow, such as mail addresses.
    public var openElsewhere: (URL) -> Void {
        get { links.openElsewhere }
        set { links.openElsewhere = newValue }
    }

    public func retry() {
        failure = nil
        restarts = []
        webPage.load(latestURL)
    }

    /// Shows the page again that a failed link was on.
    public func returnToPage() {
        latestURL = webPage.url ?? latestURL
        failure = nil
    }

    /// Stops audio and video. The rest of the page stays as it is, in case the reader comes back to it.
    func pause() {
        // At once, because the page gets another size as soon as its view is gone.
        Task.immediate { [webPage] in
            _ = try? await webPage.callJavaScript(Self.remembersPlace, contentWorld: .defaultClient)
            await webPage.pauseAllMediaPlayback()
            await webPage.closeAllMediaPresentations()
        }
    }

    /// Loads the page again after WebKit stopped it. A page that needs too much memory would go on like that forever.
    private func restart() {
        // A failure stays until the reader does something about it, but the page behind it is gone.
        if case .linkNotLoaded(let explanation) = failure { failure = .notLoaded(explanation) }
        guard failure == nil else { return }

        // Without a view, it would only take the memory that the system needs for something else.
        needsReload = currentView == nil
        guard !needsReload else { return }

        restarts.removeAll { $0.duration(to: .now) > .seconds(60) }
        if restarts.count < Self.maximumRestartsPerMinute {
            restarts.append(.now)
            // Before the first page has arrived, there is nothing to reload.
            if webPage.backForwardList.currentItem == nil { webPage.load(latestURL) } else { webPage.reload() }
        } else {
            failure = .stopped
        }
    }

    private func observe() {
        // A sequence reports only what happens after it was created, and an error ends it.
        var navigations = webPage.navigations
        observation = Task { [weak self, webPage] in
            while !Task.isCancelled {
                do {
                    for try await event in navigations {
                        self?.handle(event)
                    }
                    return
                } catch WebPage.NavigationError.pageClosed {
                    return
                } catch {
                    navigations = webPage.navigations
                    await self?.handle(error)
                }
            }
        }
    }

    private func handle(_ event: WebPage.NavigationEvent) {
        switch event {
        case .startedProvisionalNavigation:
            latestURL = webPage.url ?? latestURL
        case .receivedServerRedirect:
            break
        case .committed:
            failure = nil
        case .finished:
            // Files such as PDFs never report a paint.
            hasContent = true
        @unknown default:
            break
        }
    }

    func handle(_ error: any Error) async {
        if case WebPage.NavigationError.webContentProcessTerminated = error { return restart() }

        // Until an answer arrives, the page that was there before stays.
        let (cause, hasBegun) = if case WebPage.NavigationError.failedProvisionalNavigation(let cause) = error {
            (cause as NSError, false)
        } else {
            (error as NSError, true)
        }
        guard !cause.isInterruption else {
            // The rules for links have stopped the story itself, so there is no page behind it.
            if cause.isRefusal, webPage.backForwardList.currentItem == nil { failure = .notWebPage }
            return
        }
        // By now, the page can have its old address again.
        latestURL = (cause as? URLError)?.failingURL ?? latestURL
        let explanation = cause.localizedDescription
        if await !isPainted() {
            failure = .notLoaded(explanation)
        } else if !hasBegun {
            failure = .linkNotLoaded(explanation)
        }
        // Otherwise the connection was lost in the middle of the page. What has arrived stays readable.
    }

    /// Whether a part of the current page is on the screen. PDFs and pages with nothing but a frame never say so.
    private func isPainted() async -> Bool {
        let script = "return performance.getEntriesByName('first-contentful-paint').length > 0"
        return (try? await webPage.callJavaScript(script, contentWorld: .defaultClient)) as? Bool == true
    }

    /// Without a view, WebKit gives the page the size of a desktop window.
    private static let remembersPlace = """
        window.place = { y: scrollY, width: innerWidth, height: document.documentElement.scrollHeight };
        """

    /// For half a second, because WebKit moves the page too while it gets its size back.
    private static let returnsToPlace = """
        const place = window.place;
        if (!place) return;
        window.place = undefined;
        await new Promise(resolve => {
            const end = performance.now() + 500;
            const timer = setInterval(() => {
                const root = document.documentElement;
                const y = innerWidth === place.width ? place.y : place.y / place.height * root.scrollHeight;
                if (Math.abs(scrollY - y) > 1) scrollTo({ top: y, behavior: "instant" });
                if (performance.now() > end) stop();
            }, 16);
            const stop = () => {
                clearInterval(timer);
                resolve();
            };
            for (const event of ["touchstart", "wheel", "mousedown", "keydown"]) {
                addEventListener(event, stop, { once: true, passive: true });
            }
        });
        """

    /// WebKit says nothing about a window that a script opens. One that the reader asked for replaces the page, and any
    /// other, such as an advertisement, stays closed.
    private static let windowsOpenHere = WKUserScript(
        source: """
            window.open = address => {
                if (address && address !== "about:blank" && navigator.userActivation.isActive) {
                    top.location.href = new URL(address, document.baseURI);
                }
                return null;
            };
            """,
        injectionTime: .atDocumentStart,
        forMainFrameOnly: false
    )

    /// Tells when a part of the page is on the screen. WebKit itself only tells when everything has arrived.
    private static let reportsPaint = WKUserScript(
        source: """
            new PerformanceObserver(() => webkit.messageHandlers.paint.postMessage(null)).observe({ type: "paint" });
            """,
        injectionTime: .atDocumentStart,
        forMainFrameOnly: true,
        in: .defaultClient
    )
}

/// WebKit keeps it as long as the web page, so it must not keep the article too.
private final class PaintHandler: NSObject, WKScriptMessageHandler {
    weak var page: ArticlePage?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        page?.hasContent = true
    }
}

extension NSError {
    /// Whether something else took over: another page, the rules for links, or the player for a video or sound file.
    fileprivate var isInterruption: Bool {
        switch domain {
        case NSURLErrorDomain: code == NSURLErrorCancelled
        case "WebKitErrorDomain": isRefusal || code == 204
        default: false
        }
    }

    /// Whether the rules for links stopped the page.
    fileprivate var isRefusal: Bool { domain == "WebKitErrorDomain" && code == 102 }
}
