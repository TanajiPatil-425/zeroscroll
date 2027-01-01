package com.zeroscroll.android

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import org.json.JSONObject
import java.util.Locale

private fun isAllowedBrowsingHost(host: String?): Boolean {
    val normalized = host?.lowercase(Locale.ROOT) ?: return false
    return normalized == "youtu.be" ||
        normalized == "youtube.com" ||
        normalized.endsWith(".youtube.com") ||
        normalized == "instagram.com" ||
        normalized.endsWith(".instagram.com")
}

private fun isFilterHost(host: String?, platform: PlatformTab): Boolean {
    val normalized = host?.lowercase(Locale.ROOT)
    return when (platform) {
        PlatformTab.YOUTUBE ->
            normalized == "m.youtube.com" || normalized == "www.youtube.com"
        PlatformTab.INSTAGRAM -> normalized == "www.instagram.com"
        PlatformTab.FOCUS -> false
    }
}

class CleanWebViewClientView(context: Context) : WebView(context) {
    var platform: PlatformTab = PlatformTab.YOUTUBE
    @Volatile var appState: AppState? = null
    var onScrollDirection: ((Boolean) -> Unit)? = null
    private var accumulatedDown = 0
    private var accumulatedUp = 0
    private var navigationFailed = false
    private var disposed = false
    private var lastFilterSettingsRevision = -1

    @SuppressLint("SetJavaScriptEnabled")
    fun configure(appState: AppState, platform: PlatformTab) {
        this.appState = appState
        this.platform = platform
        setBackgroundColor(Color.BLACK)
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.loadsImagesAutomatically = true
        settings.mediaPlaybackRequiresUserGesture = false
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        addJavascriptInterface(StatusBridge(this), "ZeroScrollAndroid")
        webViewClient = BrowserClient(this)
        setOnScrollChangeListener { _, _, scrollY, _, oldScrollY ->
            val delta = scrollY - oldScrollY
            if (scrollY <= 1) {
                accumulatedDown = 0
                accumulatedUp = 0
                onScrollDirection?.invoke(false)
            } else if (delta > 0) {
                accumulatedDown += delta
                accumulatedUp = 0
                if (accumulatedDown >= (32 * resources.displayMetrics.density).toInt()) {
                    onScrollDirection?.invoke(true)
                    accumulatedDown = 0
                }
            } else if (delta < 0) {
                accumulatedUp -= delta
                accumulatedDown = 0
                if (accumulatedUp >= (12 * resources.displayMetrics.density).toInt()) {
                    onScrollDirection?.invoke(false)
                    accumulatedUp = 0
                }
            }
        }
    }

    fun applySettingsIfChanged(revision: Int) {
        if (revision == lastFilterSettingsRevision) return
        lastFilterSettingsRevision = revision
        injectEarlyScripts(url)
        injectFullFilter(url)
    }

    fun reloadClean(startUrl: String) {
        if (navigationFailed || url.isNullOrBlank()) {
            navigationFailed = false
            appState?.loadErrorMessages?.remove(platform)
            loadUrl(startUrl)
        } else {
            reload()
        }
    }

    fun dispose() {
        if (disposed) return
        disposed = true
        stopLoading()
        appState?.unregisterWebView(platform, this)
        removeJavascriptInterface("ZeroScrollAndroid")
        destroy()
    }

    private class BrowserClient(private val view: CleanWebViewClientView) : WebViewClient() {
        override fun shouldOverrideUrlLoading(
            webView: WebView,
            request: WebResourceRequest
        ): Boolean {
            val uri = request.url
            if (!request.isForMainFrame) return false
            if (uri.scheme.equals("http", true) || uri.scheme.equals("https", true)) {
                return !isAllowedBrowsingHost(uri.host)
            }
            return true
        }

        override fun onPageStarted(view: WebView, url: String?, favicon: android.graphics.Bitmap?) {
            super.onPageStarted(view, url, favicon)
            this.view.navigationFailed = false
            this.view.appState?.updateWebHost(this.view.platform, url)
            this.view.appState?.loadErrorMessages?.remove(this.view.platform)
            this.view.injectEarlyScripts(url)
            this.view.updateNavigationState()
        }

        override fun onPageFinished(view: WebView, url: String?) {
            super.onPageFinished(view, url)
            this.view.updateNavigationState()
            this.view.injectFullFilter(url)
        }

        override fun doUpdateVisitedHistory(view: WebView, url: String?, isReload: Boolean) {
            super.doUpdateVisitedHistory(view, url, isReload)
            this.view.updateNavigationState()
        }

        override fun onReceivedError(
            view: WebView,
            request: WebResourceRequest,
            error: android.webkit.WebResourceError
        ) {
            super.onReceivedError(view, request, error)
            if (request.isForMainFrame) {
                this.view.navigationFailed = true
                this.view.appState?.loadErrorMessages?.set(
                    this.view.platform,
                    "Can’t load this page. Check your connection and retry."
                )
            }
        }

        override fun onReceivedHttpError(
            view: WebView,
            request: WebResourceRequest,
            errorResponse: android.webkit.WebResourceResponse
        ) {
            super.onReceivedHttpError(view, request, errorResponse)
            if (request.isForMainFrame && errorResponse.statusCode >= 500) {
                this.view.navigationFailed = true
                this.view.appState?.loadErrorMessages?.set(
                    this.view.platform,
                    "This page could not be loaded. Retry when your connection is available."
                )
            }
        }
    }

    private fun injectEarlyScripts(rawUrl: String?) {
        val uri = runCatching { Uri.parse(rawUrl) }.getOrNull() ?: return
        if (!isFilterHost(uri.host, platform)) return
        evaluateJavascript(bridgeScript, null)
        evaluateJavascript(configurationScript(), null)
        evaluateJavascript(earlyHideScript(uri), null)
    }

    private fun injectFullFilter(rawUrl: String?) {
        val uri = runCatching { Uri.parse(rawUrl) }.getOrNull() ?: return
        if (!isFilterHost(uri.host, platform)) return
        val asset = if (platform == PlatformTab.YOUTUBE) "youtube.js" else "instagram.js"
        val script = runCatching {
            context.assets.open(asset).bufferedReader().use { it.readText() }
        }.getOrElse {
            appState?.loadErrorMessages?.set(
                platform,
                "The bundled ${platform.name.lowercase(Locale.ROOT)} filter could not be loaded."
            )
            return
        }
        evaluateJavascript(bridgeScript, null)
        evaluateJavascript(configurationScript(), null)
        evaluateJavascript(script, null)
    }

    private fun configurationScript(): String = when (platform) {
        PlatformTab.YOUTUBE -> """
            window.__ZEROSCROLL_CONFIG__ = {
              hideShorts: true,
              hideRecommendations: ${appState?.hideYTRecommendations == true},
              hideComments: ${appState?.hideYTComments == true},
              blockAds: ${appState?.blockYTAds == true},
              blockEndScreens: ${appState?.blockEndScreens == true},
              stopAutoplay: ${appState?.stopAutoplay == true},
              grayscale: ${appState?.ytGrayscale == true}
            };
        """.trimIndent()
        PlatformTab.INSTAGRAM -> """
            window.__ZEROSCROLL_CONFIG__ = {
              hideReels: true,
              hideExplore: ${appState?.hideIGExplore == true},
              hideSuggested: ${appState?.hideIGSuggested == true},
              blockAds: ${appState?.blockIGAds == true},
              hideStories: ${appState?.hideIGStories == true},
              hideComments: ${appState?.hideIGComments == true},
              hideHomeFeed: ${appState?.hideIGHomeFeed == true},
              hideReposts: ${appState?.hideIGReposts == true}
            };
        """.trimIndent()
        PlatformTab.FOCUS -> ""
    }

    private fun earlyHideScript(uri: Uri): String {
        val rules = when (platform) {
            PlatformTab.YOUTUBE -> """
                ytm-reel-shelf-renderer,
                ytm-rich-section-renderer:has(ytm-reel-shelf-renderer),
                ytm-pivot-bar-item-renderer:has(a[href*='/shorts']),
                a[href*='/shorts'] { display:none!important; }
            """.trimIndent()
            PlatformTab.INSTAGRAM -> buildString {
                append(
                    "nav[role='navigation'] a[href^='/reels']," +
                        "nav[role='navigation'] a[href^='/reel/']," +
                        "[role='navigation'] a[href^='/reels']," +
                        "[role='navigation'] a[href^='/reel/']," +
                        "footer nav a[href^='/reels']," +
                        "footer nav a[href^='/reel/']"
                )
                if (appState?.hideIGExplore == true) append(",a[href^='/explore']")
                append("{display:none!important;}")
                if (uri.path?.matches(Regex("^/reels?(/|$).*")) == true) {
                    append("main,[role='main']{display:none!important;}")
                }
            }
            PlatformTab.FOCUS -> ""
        }
        val navLayout = if (platform == PlatformTab.INSTAGRAM) {
            "nav[role='navigation']:has(a[href^='/direct/inbox'])," +
                "[role='navigation']:has(a[href^='/direct/inbox']),footer nav" +
                "{display:flex!important;justify-content:space-around!important;" +
                "align-items:center!important;}"
        } else {
            ""
        }
        return """
            (function() {
              var id = "zeroscroll-android-early-hide";
              function install() {
                var root = document.documentElement;
                if (!root) return;
                var style = document.getElementById(id) || document.createElement("style");
                style.id = id;
                style.textContent = ${JSONObject.quote(rules + navLayout)};
                if (!style.parentNode) root.insertBefore(style, root.firstChild);
              }
              install();
              if (!document.documentElement) {
                document.addEventListener("readystatechange", install);
              }
            })();
        """.trimIndent()
    }

    private fun updateNavigationState() {
        appState?.updateNavigation(platform, canGoBack(), canGoForward())
    }

    class StatusBridge(private val view: CleanWebViewClientView) {
        @JavascriptInterface
        fun report(rawStatus: String) {
            val appState = view.appState ?: return
            if (!appState.hasTrustedCurrentHost(view.platform)) return
            val payload = runCatching { JSONObject(rawStatus) }.getOrNull() ?: return
            val platformName = payload.optString("platform")
            val expected = if (view.platform == PlatformTab.YOUTUBE) "youtube" else "instagram"
            if (platformName != expected) return
            val timestamp = payload.optLong("timestamp", 0L)
            if (timestamp <= 0L || timestamp > System.currentTimeMillis() + 60_000L) return
            val hiddenCount = payload.optInt("hiddenCount", 0)
            val navSlots = payload.optInt("navSlots", 0)
            view.post {
                appState.recordDiagnostic(
                    view.platform,
                    hiddenCount,
                    navSlots,
                    timestamp
                )
            }
        }
    }

    companion object {
        private val bridgeScript = """
            (function() {
              if (window.__ZEROSCROLL_ANDROID_BRIDGE__) return;
              var webkit = window.webkit = window.webkit || {};
              var handlers = webkit.messageHandlers = webkit.messageHandlers || {};
              handlers.zeroScrollStatus = handlers.zeroScrollStatus || {
                postMessage: function(value) {
                  if (window.ZeroScrollAndroid) {
                    window.ZeroScrollAndroid.report(JSON.stringify(value));
                  }
                }
              };
              window.__ZEROSCROLL_ANDROID_BRIDGE__ = true;
            })();
        """.trimIndent()
    }
}

@Composable
fun CleanWebView(
    appState: AppState,
    platform: PlatformTab,
    visible: Boolean,
    modifier: Modifier = Modifier,
    onScrollDirection: (Boolean) -> Unit
) {
    val filterRevision = appState.filterSettingsRevision
    AndroidView(
        modifier = modifier,
        factory = { context ->
            CleanWebViewClientView(context).also { webView ->
                webView.configure(appState, platform)
                webView.onScrollDirection = onScrollDirection
                webView.applySettingsIfChanged(filterRevision)
                appState.registerWebView(platform, webView)
                webView.loadUrl(appState.configuredStartUrl(platform))
            }
        },
        update = { webView ->
            webView.visibility = if (visible) View.VISIBLE else View.INVISIBLE
            webView.onScrollDirection = onScrollDirection
            webView.applySettingsIfChanged(filterRevision)
        },
        onRelease = { webView -> webView.dispose() }
    )
}
