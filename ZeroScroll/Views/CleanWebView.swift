import Foundation
import SwiftUI
import UIKit
import WebKit

struct CleanWebViewActions {
    let goBack: () -> Void
    let goForward: () -> Void
    let goHome: () -> Void
    let copyCurrentLink: () -> Bool
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
struct CleanWebView: UIViewRepresentable {
    let platform: PlatformTab
    @ObservedObject var appState: AppState
    let reloadToken: Int

    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var loadErrorMessage: String?

    var onActions: ((CleanWebViewActions) -> Void)?

    init(
        platform: PlatformTab,
        appState: AppState,
        reloadToken: Int = 0,
        canGoBack: Binding<Bool> = .constant(false),
        canGoForward: Binding<Bool> = .constant(false),
        loadErrorMessage: Binding<String?> = .constant(nil),
        onActions: ((CleanWebViewActions) -> Void)? = nil
    ) {
        self.platform = platform
        _appState = ObservedObject(wrappedValue: appState)
        self.reloadToken = reloadToken
        _canGoBack = canGoBack
        _canGoForward = canGoForward
        _loadErrorMessage = loadErrorMessage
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
        configuration.allowsPictureInPictureMediaPlayback = true

        let userContentController = WKUserContentController()
        context.coordinator.installMessageHandler(in: userContentController)
        context.coordinator.installScripts(
            in: userContentController,
            configurationScript: configurationScript,
            earlyHideScript: earlyHideScript,
            filterScript: filterScript,
            backgroundAudioScript: backgroundAudioScript
        )
        configuration.userContentController = userContentController

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.attachScrollViewDelegate(to: webView.scrollView)

        context.coordinator.webView = webView
        context.coordinator.platform = platform
        context.coordinator.startURL = configuredStartURL
        context.coordinator.reloadToken = reloadToken
        context.coordinator.observeNavigationState(of: webView)
        context.coordinator.observeApplicationLifecycle()

        let initialNavigation = appState.incomingNavigation?.platform == platform
            ? appState.incomingNavigation
            : nil
        context.coordinator.lastIncomingNavigationID = initialNavigation?.id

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
            },
            copyCurrentLink: { [weak webView] in
                guard let url = webView?.url else { return false }
                UIPasteboard.general.url = url
                return true
            }
        ))

        webView.load(URLRequest(url: initialNavigation?.url ?? configuredStartURL))
        if let initialNavigation {
            let state = appState
            Task { @MainActor in
                state.consumeIncomingNavigation(id: initialNavigation.id)
            }
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.attachScrollViewDelegate(to: webView.scrollView)

        let newStartURL = configuredStartURL
        let startURLChanged = coordinator.startURL != newStartURL
        let reloadTokenChanged = coordinator.reloadToken != reloadToken
        let platformChanged = coordinator.platform != platform
        let newConfigurationScript = configurationScript
        let configurationChanged = coordinator.configurationScript != newConfigurationScript
        let newBackgroundAudioScript = backgroundAudioScript
        let backgroundAudioScriptChanged =
            coordinator.backgroundAudioScript != newBackgroundAudioScript
        let incomingNavigation = appState.incomingNavigation
        let shouldLoadIncomingNavigation =
            incomingNavigation?.platform == platform &&
            incomingNavigation?.id != coordinator.lastIncomingNavigationID

        if platformChanged || configurationChanged || backgroundAudioScriptChanged {
            let filterScript = platformChanged ? loadFilterScript() : coordinator.filterScript
            coordinator.installScripts(
                in: webView.configuration.userContentController,
                configurationScript: newConfigurationScript,
                earlyHideScript: earlyHideScript,
                filterScript: filterScript,
                backgroundAudioScript: newBackgroundAudioScript
            )
            coordinator.platform = platform
        }

        coordinator.startURL = newStartURL
        coordinator.reloadToken = reloadToken

        if shouldLoadIncomingNavigation, let incomingNavigation {
            coordinator.lastIncomingNavigationID = incomingNavigation.id
            webView.load(URLRequest(url: incomingNavigation.url))
            let state = appState
            Task { @MainActor in
                state.consumeIncomingNavigation(id: incomingNavigation.id)
            }
        } else if startURLChanged {
            webView.load(URLRequest(url: newStartURL))
        } else if reloadTokenChanged {
            coordinator.reloadClean(webView)
        } else if platformChanged || configurationChanged || backgroundAudioScriptChanged {
            coordinator.synchronizeConfiguration(in: webView)
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.detachScrollViewDelegate(from: uiView.scrollView)
        coordinator.stopObservingApplicationLifecycle()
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
                hideShorts: true,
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
                hideReels: true,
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

    private var backgroundAudioScript: String? {
        guard platform == .youtube, appState.backgroundAudioEnabled else { return nil }
        return """
        (function () {
            var allowedHosts = ["youtube.com", "m.youtube.com", "www.youtube.com", "music.youtube.com"];
            if (allowedHosts.indexOf(window.location.hostname.toLowerCase()) === -1) return;

            var stateKey = "__ZEROSCROLL_BACKGROUND_AUDIO_VISIBILITY__";
            if (window[stateKey]) return;

            var hiddenPrototype = Object.getOwnPropertyDescriptor(Document.prototype, "hidden");
            var visibilityPrototype = Object.getOwnPropertyDescriptor(Document.prototype, "visibilityState");
            if (!hiddenPrototype || !hiddenPrototype.get ||
                !visibilityPrototype || !visibilityPrototype.get) return;

            var originalHidden = Object.getOwnPropertyDescriptor(document, "hidden");
            var originalVisibility = Object.getOwnPropertyDescriptor(document, "visibilityState");
            var isActuallyHidden = function () {
                return hiddenPrototype.get.call(document);
            };
            var hasActiveAudio = function () {
                return Array.prototype.some.call(
                    document.querySelectorAll("audio, video"),
                    function (media) {
                        return !media.paused && !media.ended &&
                            media.readyState >= 2 && !media.muted && media.volume > 0;
                    }
                );
            };
            var keepVisibleForAudio = function () {
                return isActuallyHidden() && hasActiveAudio();
            };
            var visibilityHandler = function (event) {
                if (keepVisibleForAudio()) event.stopImmediatePropagation();
            };

            Object.defineProperty(document, "hidden", {
                configurable: true,
                get: function () {
                    return keepVisibleForAudio() ? false : hiddenPrototype.get.call(document);
                }
            });
            Object.defineProperty(document, "visibilityState", {
                configurable: true,
                get: function () {
                    return keepVisibleForAudio()
                        ? "visible"
                        : visibilityPrototype.get.call(document);
                }
            });
            document.addEventListener("visibilitychange", visibilityHandler, true);
            window[stateKey] = {
                originalHidden: originalHidden,
                originalVisibility: originalVisibility,
                visibilityHandler: visibilityHandler
            };
        })();
        """
    }

    private var backgroundAudioCleanupScript: String {
        """
        (function () {
            var stateKey = "__ZEROSCROLL_BACKGROUND_AUDIO_VISIBILITY__";
            var state = window[stateKey];
            if (!state) return;
            document.removeEventListener("visibilitychange", state.visibilityHandler, true);
            if (state.originalHidden) {
                Object.defineProperty(document, "hidden", state.originalHidden);
            } else {
                delete document.hidden;
            }
            if (state.originalVisibility) {
                Object.defineProperty(document, "visibilityState", state.originalVisibility);
            } else {
                delete document.visibilityState;
            }
            delete window[stateKey];
        })();
        """
    }

    private var earlyHideScript: String {
        switch platform {
        case .youtube:
            return """
            (function () {
                if (window.location.hostname !== "m.youtube.com") return;
                var id = "zeroscroll-youtube-early-hide";
                var css = [
                    "ytm-reel-shelf-renderer",
                    "ytm-rich-section-renderer:has(ytm-reel-shelf-renderer)",
                    "ytm-pivot-bar-item-renderer:has(a[href*='/shorts'])",
                    "a[href*='/shorts']"
                ].join(",") + "{display:none!important;}";

                function install() {
                    var root = document.documentElement;
                    if (!root) return;
                    var style = document.getElementById(id);
                    if (!style) {
                        style = document.createElement("style");
                        style.id = id;
                        root.insertBefore(style, root.firstChild);
                    }
                    if (style.textContent !== css) style.textContent = css;
                }

                install();
                if (!document.documentElement) {
                    document.addEventListener("readystatechange", install);
                }
            })();
            """
        case .instagram:
            return """
            (function () {
                if (window.location.hostname !== "www.instagram.com") return;
                var id = "zeroscroll-instagram-early-hide";
                var selectors = [
                    "nav[role='navigation'] a[href^='/reels']",
                    "nav[role='navigation'] a[href^='/reel/']",
                    "[role='navigation'] a[href^='/reels']",
                    "[role='navigation'] a[href^='/reel/']",
                    "footer nav a[href^='/reels']",
                    "footer nav a[href^='/reel/']",
                    "nav[role='navigation'] li:has(a[href^='/reels'])",
                    "nav[role='navigation'] li:has(a[href^='/reel/'])",
                    "[role='navigation'] li:has(a[href^='/reels'])",
                    "[role='navigation'] li:has(a[href^='/reel/'])"
                ];
                if (\(appState.hideIGExplore)) {
                    selectors.push(
                        "nav[role='navigation'] a[href^='/explore']",
                        "[role='navigation'] a[href^='/explore']",
                        "footer nav a[href^='/explore']",
                        "nav[role='navigation'] li:has(a[href^='/explore'])",
                        "[role='navigation'] li:has(a[href^='/explore'])"
                    );
                }
                if (/^\\/reels?(?:\\/|$)/.test(window.location.pathname)) {
                    selectors.push("main", "[role='main']");
                }
                var css = selectors.join(",") + "{display:none!important;}";

                function install() {
                    var root = document.documentElement;
                    if (!root) return;
                    var style = document.getElementById(id);
                    if (!style) {
                        style = document.createElement("style");
                        style.id = id;
                        root.insertBefore(style, root.firstChild);
                    }
                    if (style.textContent !== css) style.textContent = css;
                }

                install();
                if (!document.documentElement) {
                    document.addEventListener("readystatechange", install);
                }
            })();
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
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, UIScrollViewDelegate {
        var parent: CleanWebView
        weak var webView: WKWebView?
        weak var previousScrollViewDelegate: UIScrollViewDelegate?
        var platform: PlatformTab?
        var startURL: URL?
        var reloadToken: Int?
        var lastIncomingNavigationID: UUID?
        private(set) var configurationScript = ""
        private(set) var earlyHideScript = ""
        private(set) var filterScript = ""
        private(set) var backgroundAudioScript: String?
        private var lastSynchronizedSource: String?
        private var statusHandlerInstalled = false
        private var backObservation: NSKeyValueObservation?
        private var forwardObservation: NSKeyValueObservation?
        private var lastNavigationFailed = false
        private var previousContentOffsetY: CGFloat?
        private var accumulatedDownwardScroll: CGFloat = 0
        private var accumulatedUpwardScroll: CGFloat = 0
        private var willResignActiveObserver: NSObjectProtocol?
        private var didEnterBackgroundObserver: NSObjectProtocol?
        private var didBecomeActiveObserver: NSObjectProtocol?

        init(parent: CleanWebView) {
            self.parent = parent
            super.init()
        }

        deinit {
            backObservation?.invalidate()
            forwardObservation?.invalidate()
            if let willResignActiveObserver {
                NotificationCenter.default.removeObserver(willResignActiveObserver)
            }
            if let didEnterBackgroundObserver {
                NotificationCenter.default.removeObserver(didEnterBackgroundObserver)
            }
            if let didBecomeActiveObserver {
                NotificationCenter.default.removeObserver(didBecomeActiveObserver)
            }
        }

        func observeApplicationLifecycle() {
            guard willResignActiveObserver == nil else { return }
            let center = NotificationCenter.default
            willResignActiveObserver = center.addObserver(
                forName: UIApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.prepareBackgroundPlayback()
                }
            }
            didEnterBackgroundObserver = center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.resumeBackgroundPlayback()
                }
            }
            didBecomeActiveObserver = center.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.clearBackgroundPlaybackTracking()
                }
            }
        }

        func stopObservingApplicationLifecycle() {
            let center = NotificationCenter.default
            if let willResignActiveObserver {
                center.removeObserver(willResignActiveObserver)
                self.willResignActiveObserver = nil
            }
            if let didEnterBackgroundObserver {
                center.removeObserver(didEnterBackgroundObserver)
                self.didEnterBackgroundObserver = nil
            }
            if let didBecomeActiveObserver {
                center.removeObserver(didBecomeActiveObserver)
                self.didBecomeActiveObserver = nil
            }
            clearBackgroundPlaybackTracking()
        }

        private func prepareBackgroundPlayback() {
            guard parent.platform == .youtube,
                  parent.appState.backgroundAudioEnabled
            else {
                return
            }
            webView?.evaluateJavaScript(backgroundPlaybackPrepareScript)
        }

        private func resumeBackgroundPlayback() {
            guard parent.platform == .youtube,
                  parent.appState.backgroundAudioEnabled
            else {
                return
            }
            webView?.evaluateJavaScript(backgroundPlaybackResumeScript)
        }

        private func clearBackgroundPlaybackTracking() {
            guard parent.platform == .youtube else { return }
            webView?.evaluateJavaScript(backgroundPlaybackCleanupScript)
        }

        private var backgroundPlaybackPrepareScript: String {
            """
            (function () {
                var allowedHosts = ["youtube.com", "m.youtube.com", "www.youtube.com", "music.youtube.com"];
                if (allowedHosts.indexOf(window.location.hostname.toLowerCase()) === -1) return;

                var video = Array.prototype.find.call(
                    document.querySelectorAll("video"),
                    function (item) { return !item.paused && !item.ended; }
                );
                if (!video) return;

                var key = "__ZEROSCROLL_BACKGROUND_PLAYBACK__";
                var previous = window[key];
                if (previous && previous.video && previous.pauseHandler) {
                    document.removeEventListener("pause", previous.pauseHandler, true);
                }
                var hiddenDescriptor = Object.getOwnPropertyDescriptor(Document.prototype, "hidden");
                var isActuallyHidden = function () {
                    return hiddenDescriptor && hiddenDescriptor.get
                        ? hiddenDescriptor.get.call(document)
                        : document.hidden;
                };
                var state = {
                    video: video,
                    wasPlaying: true,
                    resumeDeadline: Date.now() + 3000,
                    pauseHandler: null
                };
                state.pauseHandler = function (event) {
                    if (!isActuallyHidden() || !state.wasPlaying ||
                        Date.now() > state.resumeDeadline || video.ended) return;
                    event.stopImmediatePropagation();
                    if (video.paused) video.play().catch(function () {});
                };
                document.addEventListener("pause", state.pauseHandler, true);
                window[key] = state;
            })();
            """
        }

        private var backgroundPlaybackResumeScript: String {
            """
            (function () {
                var allowedHosts = ["m.youtube.com", "www.youtube.com", "music.youtube.com"];
                if (allowedHosts.indexOf(window.location.hostname.toLowerCase()) === -1) return;
                var state = window["__ZEROSCROLL_BACKGROUND_PLAYBACK__"];
                if (state && state.wasPlaying && Date.now() <= state.resumeDeadline &&
                    state.video && state.video.paused && !state.video.ended) {
                    state.video.play().catch(function () {});
                }
            })();
            """
        }

        private var backgroundPlaybackCleanupScript: String {
            """
            (function () {
                var state = window["__ZEROSCROLL_BACKGROUND_PLAYBACK__"];
                if (!state) return;
                if (state.video && state.pauseHandler) {
                    document.removeEventListener("pause", state.pauseHandler, true);
                }
                delete window["__ZEROSCROLL_BACKGROUND_PLAYBACK__"];
            })();
            """
        }

        func observeNavigationState(of webView: WKWebView) {
            guard backObservation == nil, forwardObservation == nil else { return }
            backObservation = webView.observe(\.canGoBack, options: [.initial, .new]) {
                [weak self, weak webView] _, _ in
                Task { @MainActor [weak self, weak webView] in
                    guard let self, let webView else { return }
                    self.parent.canGoBack = webView.canGoBack
                }
            }
            forwardObservation = webView.observe(\.canGoForward, options: [.initial, .new]) {
                [weak self, weak webView] _, _ in
                Task { @MainActor [weak self, weak webView] in
                    guard let self, let webView else { return }
                    self.parent.canGoForward = webView.canGoForward
                }
            }
        }

        func attachScrollViewDelegate(to scrollView: UIScrollView) {
            guard scrollView.delegate !== self else { return }
            previousScrollViewDelegate = scrollView.delegate
            scrollView.delegate = self
        }

        func detachScrollViewDelegate(from scrollView: UIScrollView) {
            if scrollView.delegate === self {
                scrollView.delegate = previousScrollViewDelegate
            }
            previousScrollViewDelegate = nil
        }

        override func responds(to aSelector: Selector!) -> Bool {
            super.responds(to: aSelector) ||
                previousScrollViewDelegate?.responds(to: aSelector) == true
        }

        override func forwardingTarget(for aSelector: Selector!) -> Any? {
            guard let previousScrollViewDelegate,
                  previousScrollViewDelegate.responds(to: aSelector)
            else {
                return super.forwardingTarget(for: aSelector)
            }
            return previousScrollViewDelegate
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            defer {
                previousScrollViewDelegate?.scrollViewDidScroll?(scrollView)
            }

            guard let platform,
                  webView?.scrollView === scrollView
            else {
                return
            }

            let offsetY = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
            let visibleHeight = scrollView.bounds.height -
                scrollView.adjustedContentInset.top -
                scrollView.adjustedContentInset.bottom
            let contentHeight = scrollView.contentSize.height
            let isAtBottomOrContentFits = contentHeight <= visibleHeight ||
                offsetY + visibleHeight >= contentHeight - 2
            guard parent.appState.autoHideTopBarEnabled,
                  parent.appState.selectedTab == platform
            else {
                previousContentOffsetY = offsetY
                accumulatedDownwardScroll = 0
                accumulatedUpwardScroll = 0
                parent.appState.setTopBarCollapsed(false, for: platform)
                return
            }

            if offsetY <= 1 {
                previousContentOffsetY = offsetY
                accumulatedDownwardScroll = 0
                accumulatedUpwardScroll = 0
                parent.appState.setTopBarCollapsed(false, for: platform)
                return
            }

            guard let previousContentOffsetY else {
                self.previousContentOffsetY = offsetY
                return
            }

            let delta = offsetY - previousContentOffsetY
            self.previousContentOffsetY = offsetY
            if delta > 0 {
                accumulatedDownwardScroll += delta
                accumulatedUpwardScroll = 0
                if accumulatedDownwardScroll >= 32 {
                    parent.appState.setTopBarCollapsed(true, for: platform)
                }
            } else if delta < 0 {
                guard !isAtBottomOrContentFits else {
                    accumulatedUpwardScroll = 0
                    return
                }
                accumulatedUpwardScroll -= delta
                accumulatedDownwardScroll = 0
                if accumulatedUpwardScroll >= 12 {
                    parent.appState.setTopBarCollapsed(false, for: platform)
                }
            }
        }

        func reloadClean(_ webView: WKWebView) {
            let shouldLoadStartURL = lastNavigationFailed || webView.url == nil
            lastNavigationFailed = false
            parent.loadErrorMessage = nil
            if shouldLoadStartURL {
                guard let startURL else { return }
                webView.load(URLRequest(url: startURL))
            } else {
                webView.reload()
            }
        }

        func installMessageHandler(in userContentController: WKUserContentController) {
            guard !statusHandlerInstalled else { return }
            userContentController.add(
                WeakScriptMessageHandler(delegate: self),
                name: "zeroScrollStatus"
            )
            statusHandlerInstalled = true
        }

        func installScripts(
            in userContentController: WKUserContentController,
            configurationScript: String,
            earlyHideScript: String,
            filterScript: String,
            backgroundAudioScript: String?
        ) {
            userContentController.removeAllUserScripts()
            userContentController.addUserScript(WKUserScript(
                source: configurationScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            ))
            userContentController.addUserScript(WKUserScript(
                source: earlyHideScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            ))
            if let backgroundAudioScript {
                userContentController.addUserScript(WKUserScript(
                    source: backgroundAudioScript,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                ))
            }
            userContentController.addUserScript(WKUserScript(
                source: filterScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))
            self.configurationScript = configurationScript
            self.earlyHideScript = earlyHideScript
            self.filterScript = filterScript
            self.backgroundAudioScript = backgroundAudioScript
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard
                message.name == "zeroScrollStatus",
                message.frameInfo.isMainFrame,
                let payload = message.body as? [String: Any],
                let platformName = payload["platform"] as? String,
                let statusPlatform = PlatformTab(rawValue: platformName),
                statusPlatform != .settings,
                isFilterStatusHost(
                    message.frameInfo.securityOrigin.host.lowercased(),
                    for: statusPlatform
                ),
                let version = payload["version"] as? Int,
                let hiddenCount = payload["hiddenCount"] as? Int,
                let navSlots = payload["navSlots"] as? Int,
                let timestamp = payload["timestamp"] as? Double,
                timestamp.isFinite
            else {
                return
            }

            parent.appState.recordFilterStatus(
                platform: statusPlatform,
                version: version,
                hiddenCount: hiddenCount,
                navSlots: navSlots,
                timestamp: Date(timeIntervalSince1970: timestamp / 1_000)
            )
        }

        func synchronizeConfiguration(in webView: WKWebView) {
            guard webView.url != nil, !webView.isLoading else { return }
            let audioVisibilitySource: String
            if parent.platform == .youtube {
                audioVisibilitySource = backgroundAudioScript ?? parent.backgroundAudioCleanupScript
            } else {
                audioVisibilitySource = ""
            }
            let source = configurationScript + "\n" + earlyHideScript + "\n" +
                filterScript + "\n" + audioVisibilitySource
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
            lastNavigationFailed = false
            parent.loadErrorMessage = nil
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
            showNavigationError(error)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            logNavigationError(error)
            updateNavigationState(webView)
            showNavigationError(error)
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
                if path == "/reel" || path.hasPrefix("/reel/") ||
                    path == "/reels" || path.hasPrefix("/reels/") {
                    return true
                }
                return parent.appState.hideIGExplore && path.contains("/explore")
            case .settings:
                return false
            }
        }

        private func isHost(_ host: String, within domain: String) -> Bool {
            host == domain || host.hasSuffix("." + domain)
        }

        private func isFilterStatusHost(_ host: String, for platform: PlatformTab) -> Bool {
            switch platform {
            case .youtube:
                isHost(host, within: "youtube.com")
            case .instagram:
                isHost(host, within: "instagram.com")
            case .settings:
                false
            }
        }

        private func updateNavigationState(_ webView: WKWebView) {
            parent.canGoBack = webView.canGoBack
            parent.canGoForward = webView.canGoForward
        }

        private func showNavigationError(_ error: Error) {
            let error = error as NSError
            guard error.domain != NSURLErrorDomain || error.code != NSURLErrorCancelled else { return }
            lastNavigationFailed = true
            parent.loadErrorMessage = "Can’t load this page. Check your connection and retry."
        }

        private func logNavigationError(_ error: Error) {
            let error = error as NSError
            guard error.domain != NSURLErrorDomain || error.code != NSURLErrorCancelled else { return }
            NSLog("ZeroScroll web navigation failed: %@", error.localizedDescription)
        }
    }
}
