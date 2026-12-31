import Foundation
import SwiftUI
import WebKit

struct CleanWebViewActions {
    let goBack: () -> Void
    let goForward: () -> Void
    let goHome: () -> Void
}

@MainActor
struct CleanWebView: UIViewRepresentable {
    let platform: PlatformTab
    @ObservedObject var appState: AppState
    let reloadToken: Int

    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool

    var onActions: ((CleanWebViewActions) -> Void)?

    init(
        platform: PlatformTab,
        appState: AppState,
        reloadToken: Int = 0,
        canGoBack: Binding<Bool> = .constant(false),
        canGoForward: Binding<Bool> = .constant(false),
        onActions: ((CleanWebViewActions) -> Void)? = nil
    ) {
        self.platform = platform
        _appState = ObservedObject(wrappedValue: appState)
        self.reloadToken = reloadToken
        _canGoBack = canGoBack
        _canGoForward = canGoForward
        self.onActions = onActions
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let filterScript = loadFilterScript()
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore.default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        let userContentController = WKUserContentController()
        context.coordinator.installScripts(
            in: userContentController,
            configurationScript: configurationScript,
            filterScript: filterScript
        )
        configuration.userContentController = userContentController

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        context.coordinator.webView = webView
        context.coordinator.platform = platform
        context.coordinator.startURL = configuredStartURL
        context.coordinator.reloadToken = reloadToken

        onActions?(CleanWebViewActions(
            goBack: { [weak webView] in
                guard let webView, webView.canGoBack else { return }
                webView.goBack()
            },
            goForward: { [weak webView] in
                guard let webView, webView.canGoForward else { return }
                webView.goForward()
            },
            goHome: { [weak webView] in
                guard let webView else { return }
                webView.load(URLRequest(url: self.configuredStartURL))
            }
        ))

        webView.load(URLRequest(url: configuredStartURL))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self

        let newStartURL = configuredStartURL
        let startURLChanged = coordinator.startURL != newStartURL
        let reloadTokenChanged = coordinator.reloadToken != reloadToken
        let platformChanged = coordinator.platform != platform
        let newConfigurationScript = configurationScript
        let configurationChanged = coordinator.configurationScript != newConfigurationScript

        if platformChanged || configurationChanged {
            let filterScript = platformChanged ? loadFilterScript() : coordinator.filterScript
            coordinator.installScripts(
                in: webView.configuration.userContentController,
                configurationScript: newConfigurationScript,
                filterScript: filterScript
            )
            coordinator.platform = platform
        }

        coordinator.startURL = newStartURL
        coordinator.reloadToken = reloadToken

        if startURLChanged {
            webView.load(URLRequest(url: newStartURL))
        } else if reloadTokenChanged {
            webView.reload()
        } else if platformChanged || configurationChanged {
            coordinator.synchronizeConfiguration(in: webView)
        }
    }

    private var configuredStartURL: URL {
        let rawValue: String
        switch platform {
        case .youtube:
            rawValue = appState.ytStartPage.rawValue
        case .instagram:
            rawValue = appState.igStartPage.rawValue
        case .settings:
            preconditionFailure("CleanWebView only supports YouTube and Instagram.")
        }

        guard let url = URL(string: rawValue) else {
            preconditionFailure("Invalid start URL for \(platform.rawValue): \(rawValue)")
        }
        return url
    }

    private var configurationScript: String {
        switch platform {
        case .youtube:
            return """
            window.__ZEROSCROLL_CONFIG__ = {
                hideShorts: \(appState.hideShorts),
                hideRecommendations: \(appState.hideYTRecommendations),
                hideComments: \(appState.hideYTComments),
                blockAds: \(appState.blockYTAds),
                blockEndScreens: \(appState.blockEndScreens),
                stopAutoplay: \(appState.stopAutoplay),
                grayscale: \(appState.ytGrayscale)
            };
            """
        case .instagram:
            return """
            window.__ZEROSCROLL_CONFIG__ = {
                hideReels: \(appState.hideReels),
                hideExplore: \(appState.hideIGExplore),
                hideSuggested: \(appState.hideIGSuggested),
                blockAds: \(appState.blockIGAds),
                hideStories: \(appState.hideIGStories),
                hideComments: \(appState.hideIGComments),
                hideHomeFeed: \(appState.hideIGHomeFeed),
                hideReposts: \(appState.hideIGReposts)
            };
            """
        case .settings:
            preconditionFailure("CleanWebView only supports YouTube and Instagram.")
        }
    }

    private func loadFilterScript() -> String {
        let resourceName: String
        switch platform {
        case .youtube:
            resourceName = "youtube"
        case .instagram:
            resourceName = "instagram"
        case .settings:
            preconditionFailure("CleanWebView only supports YouTube and Instagram.")
        }

        let url = Bundle.main.url(
            forResource: resourceName,
            withExtension: "js",
            subdirectory: "Filters"
        ) ?? Bundle.main.url(forResource: resourceName, withExtension: "js")

        guard let url else {
            preconditionFailure("Missing bundled filter script: \(resourceName).js")
        }

        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch {
            preconditionFailure("Unable to read filter script \(resourceName).js: \(error)")
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: CleanWebView
        weak var webView: WKWebView?
        var platform: PlatformTab?
        var startURL: URL?
        var reloadToken: Int?
        private(set) var configurationScript = ""
        private(set) var filterScript = ""
        private var lastSynchronizedSource: String?

        init(parent: CleanWebView) {
            self.parent = parent
            super.init()
        }

        func installScripts(
            in userContentController: WKUserContentController,
            configurationScript: String,
            filterScript: String
        ) {
            userContentController.removeAllUserScripts()
            userContentController.addUserScript(WKUserScript(
                source: configurationScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))
            userContentController.addUserScript(WKUserScript(
                source: filterScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))
            self.configurationScript = configurationScript
            self.filterScript = filterScript
        }

        func synchronizeConfiguration(in webView: WKWebView) {
            guard webView.url != nil, !webView.isLoading else { return }
            let source = configurationScript + "\n" + filterScript
            guard source != lastSynchronizedSource else { return }
            lastSynchronizedSource = source

            webView.evaluateJavaScript(source) { [weak self] _, error in
                guard let error else { return }
                NSLog("ZeroScroll filter synchronization failed: %@", error.localizedDescription)
                if self?.lastSynchronizedSource == source {
                    self?.lastSynchronizedSource = nil
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard navigationAction.targetFrame?.isMainFrame != false,
                  let url = navigationAction.request.url,
                  shouldBlock(url),
                  let startURL = parentStartURL
            else {
                decisionHandler(.allow)
                return
            }

            if webView.url != startURL {
                webView.load(URLRequest(url: startURL))
            }
            decisionHandler(.cancel)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            guard navigationAction.targetFrame == nil,
                  let url = navigationAction.request.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https"
            else {
                return nil
            }

            webView.load(navigationAction.request)
            return nil
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            updateNavigationState(webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            updateNavigationState(webView)
            synchronizeConfiguration(in: webView)
        }

        func webView(
            _ webView: WKWebView,
            didFail navigation: WKNavigation!,
            withError error: Error
        ) {
            logNavigationError(error)
            updateNavigationState(webView)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            logNavigationError(error)
            updateNavigationState(webView)
        }

        private var parentStartURL: URL? {
            switch parent.platform {
            case .youtube:
                URL(string: parent.appState.ytStartPage.rawValue)
            case .instagram:
                URL(string: parent.appState.igStartPage.rawValue)
            case .settings:
                nil
            }
        }

        private func shouldBlock(_ url: URL) -> Bool {
            guard let host = url.host?.lowercased() else { return false }
            let path = url.path

            switch parent.platform {
            case .youtube:
                guard isHost(host, within: "youtube.com") else { return false }
                return path.contains("/shorts")
            case .instagram:
                guard isHost(host, within: "instagram.com") else { return false }
                if path.contains("/reels") { return true }
                return parent.appState.hideIGExplore && path.contains("/explore")
            case .settings:
                return false
            }
        }

        private func isHost(_ host: String, within domain: String) -> Bool {
            host == domain || host.hasSuffix("." + domain)
        }

        private func updateNavigationState(_ webView: WKWebView) {
            parent.canGoBack = webView.canGoBack
            parent.canGoForward = webView.canGoForward
        }

        private func logNavigationError(_ error: Error) {
            let error = error as NSError
            guard error.domain != NSURLErrorDomain || error.code != NSURLErrorCancelled else { return }
            NSLog("ZeroScroll web navigation failed: %@", error.localizedDescription)
        }
    }
}
