(function () {
    if (window.location.hostname !== "m.youtube.com") return;

    var config = window.__ZEROSCROLL_CONFIG__ || {};
    var settings = {
        hideShorts: true,
        hideRecommendations: typeof config.hideRecommendations === "boolean" ? config.hideRecommendations : true,
        hideComments: typeof config.hideComments === "boolean" ? config.hideComments : false,
        blockAds: typeof config.blockAds === "boolean" ? config.blockAds : true,
        blockEndScreens: typeof config.blockEndScreens === "boolean" ? config.blockEndScreens : true,
        stopAutoplay: typeof config.stopAutoplay === "boolean" ? config.stopAutoplay : true,
        grayscale: typeof config.grayscale === "boolean" ? config.grayscale : false
    };
    var marker = "data-zeroscroll-youtube-hidden";
    var styleId = "zeroscroll-youtube-filter-style";
    var grayscaleAttribute = "data-zeroscroll-youtube-grayscale";
    var navigationSelector = "ytm-pivot-bar-renderer";
    var state = window.__ZEROSCROLL_YOUTUBE_FILTER__;

    if (!state) {
        state = {
            observer: null,
            resizeObserver: null,
            observedElements: new Set(),
            scheduleTimer: null,
            waitingForDocument: false,
            navigationHooksInstalled: false,
            playListenerInstalled: false,
            settings: settings,
            apply: function () {
                var root = document.documentElement;
                if (!root) return;

                var style = document.getElementById(styleId);
                if (!style) {
                    style = document.createElement("style");
                    style.id = styleId;
                    root.appendChild(style);
                }

                var css = "[" + marker + '="true"]{display:none!important;}';
                css += navigationSelector + "{" +
                    "display:grid!important;" +
                    "grid-auto-flow:column!important;" +
                    "grid-auto-columns:minmax(0,1fr)!important;" +
                    "align-items:center!important;" +
                    "justify-items:center!important;" +
                    "width:100%!important;}";
                css += navigationSelector + ' > :not([' + marker + '="true"])' + "{" +
                    "width:100%!important;" +
                    "min-width:0!important;" +
                    "flex:none!important;" +
                    "margin:0!important;}";
                if (state.settings.hideShorts) {
                    css += [
                        "ytm-reel-shelf-renderer",
                        "ytm-rich-section-renderer:has(ytm-reel-shelf-renderer)",
                        'a[href*="/shorts"]'
                    ].join(",") + "{display:none!important;}";
                }
                if (state.settings.hideRecommendations) {
                    css += [
                        'ytm-browse[page-subtype="home"] ytm-rich-grid-renderer',
                        'ytm-browse[page-subtype="home"] ytm-section-list-renderer',
                        "ytm-watch-next-secondary-results-renderer",
                        "ytm-watch-next-results-renderer"
                    ].join(",") + "{display:none!important;}";
                }
                if (state.settings.hideComments) {
                    css += [
                        "ytm-comment-section-renderer",
                        "ytm-comments-entry-point-header-renderer",
                        "ytm-comments-entry-point-teaser-renderer"
                    ].join(",") + "{display:none!important;}";
                }
                if (state.settings.blockAds) {
                    css += [
                        "ytm-ad-slot-renderer",
                        "ytm-display-ad-renderer",
                        "ytm-in-feed-ad-layout-renderer",
                        "ytm-player-ads-renderer",
                        "ytm-promoted-sparkles-web-renderer",
                        "ytm-promoted-video-renderer",
                        "ytm-search-pyv-renderer",
                        ".video-ads",
                        ".ytp-ad-module",
                        ".ytp-ad-overlay-container",
                        ".ytp-ad-player-overlay"
                    ].join(",") + "{display:none!important;}";
                }
                if (state.settings.blockEndScreens) {
                    css += [
                        ".ytp-endscreen-content",
                        ".ytp-ce-element",
                        ".ytp-ce-covering-overlay"
                    ].join(",") + "{display:none!important;}";
                }
                if (state.settings.grayscale) {
                    css += 'html[' + grayscaleAttribute + '="true"]{filter:grayscale(100%)!important;}';
                }
                if (style.textContent !== css) style.textContent = css;

                document.querySelectorAll("[" + marker + '="true"]').forEach(function (element) {
                    element.removeAttribute(marker);
                });
                if (state.settings.grayscale) {
                    root.setAttribute(grayscaleAttribute, "true");
                } else {
                    root.removeAttribute(grayscaleAttribute);
                }

                function mark(element) {
                    if (element) element.setAttribute(marker, "true");
                }

                function markMatches(selector) {
                    document.querySelectorAll(selector).forEach(mark);
                }

                function itemFor(element) {
                    return element.closest(
                        "ytm-pivot-bar-item-renderer, ytm-navigation-drawer-item-renderer, " +
                        '[role="tab"], [role="menuitem"]'
                    ) || element;
                }

                function visibleNavigationSlots(navigation) {
                    var slots = new Set();
                    navigation.querySelectorAll(
                        "ytm-pivot-bar-item-renderer, [role=\"tab\"], [role=\"menuitem\"]"
                    ).forEach(function (item) {
                        var slot = itemFor(item);
                        if (
                            slot.getAttribute(marker) === "true" ||
                            window.getComputedStyle(slot).display === "none"
                        ) return;
                        slots.add(slot);
                    });
                    return slots.size;
                }

                if (state.settings.hideShorts) {
                    markMatches("ytm-reel-shelf-renderer");
                    document.querySelectorAll("ytm-rich-section-renderer").forEach(function (section) {
                        if (section.querySelector("ytm-reel-shelf-renderer")) mark(section);
                    });
                    document.querySelectorAll("a[href]").forEach(function (link) {
                        try {
                            if (/^\/shorts(?:\/|$)/.test(new URL(link.href, window.location.href).pathname)) {
                                mark(itemFor(link));
                            }
                        } catch (_) {
                            // Ignore malformed links from page content.
                        }
                    });
                    document.querySelectorAll(
                        "ytm-pivot-bar-item-renderer, ytm-navigation-drawer-item-renderer, " +
                        '[role="tab"], [role="menuitem"], a[aria-label]'
                    ).forEach(function (item) {
                        var label = (item.getAttribute("aria-label") || item.textContent || "").trim();
                        if (/^shorts$/i.test(label)) mark(itemFor(item));
                    });
                }

                if (state.settings.hideRecommendations) {
                    markMatches(
                        'ytm-browse[page-subtype="home"] ytm-rich-grid-renderer, ' +
                        'ytm-browse[page-subtype="home"] ytm-section-list-renderer, ' +
                        "ytm-watch-next-secondary-results-renderer, ytm-watch-next-results-renderer"
                    );
                }

                if (state.settings.hideComments) {
                    markMatches(
                        "ytm-comment-section-renderer, ytm-comments-entry-point-header-renderer, " +
                        "ytm-comments-entry-point-teaser-renderer"
                    );
                }

                if (state.settings.blockAds) {
                    markMatches(
                        "ytm-ad-slot-renderer, ytm-display-ad-renderer, ytm-in-feed-ad-layout-renderer, " +
                        "ytm-player-ads-renderer, ytm-promoted-sparkles-web-renderer, " +
                        "ytm-promoted-video-renderer, ytm-search-pyv-renderer"
                    );
                }

                if (state.settings.blockEndScreens) {
                    markMatches(".ytp-endscreen-content, .ytp-ce-element, .ytp-ce-covering-overlay");
                }

                if (state.settings.stopAutoplay) {
                    document.querySelectorAll("video").forEach(function (video) {
                        if (video.closest("ytm-player, #player-container-id, .html5-video-player")) return;
                        video.autoplay = false;
                        video.removeAttribute("autoplay");
                        if (!video.paused) video.pause();
                    });
                }

                var navigationBars = document.querySelectorAll(navigationSelector);
                if (state.resizeObserver) {
                    var observedNow = new Set(navigationBars);
                    state.observedElements.forEach(function (element) {
                        if (!element.isConnected || !observedNow.has(element)) {
                            state.resizeObserver.unobserve(element);
                            state.observedElements.delete(element);
                        }
                    });
                    observedNow.forEach(function (element) {
                        if (state.observedElements.has(element)) return;
                        state.observedElements.add(element);
                        state.resizeObserver.observe(element);
                    });
                }

                var navSlots = 0;
                navigationBars.forEach(function (navigation) {
                    navSlots = Math.max(navSlots, visibleNavigationSlots(navigation));
                });
                window.webkit?.messageHandlers?.zeroScrollStatus?.postMessage({
                    platform: "youtube",
                    version: 1,
                    hiddenCount: document.querySelectorAll("[" + marker + '="true"]').length,
                    navSlots: navSlots,
                    timestamp: Date.now()
                });
            },
            schedule: function () {
                if (state.scheduleTimer !== null) {
                    window.clearTimeout(state.scheduleTimer);
                }
                state.scheduleTimer = window.setTimeout(function () {
                    state.scheduleTimer = null;
                    state.apply();
                }, 120);
            },
            installNavigationHooks: function () {
                if (state.navigationHooksInstalled) return;
                state.navigationHooksInstalled = true;

                ["pushState", "replaceState"].forEach(function (method) {
                    var original = window.history[method];
                    if (typeof original !== "function") return;
                    window.history[method] = function () {
                        var result = original.apply(this, arguments);
                        state.schedule();
                        return result;
                    };
                });
                window.addEventListener("popstate", function () {
                    state.schedule();
                });
            },
            install: function () {
                if (!document.documentElement) {
                    if (!state.waitingForDocument) {
                        state.waitingForDocument = true;
                        document.addEventListener("DOMContentLoaded", function () {
                            state.waitingForDocument = false;
                            state.install();
                        }, { once: true });
                    }
                    return;
                }

                state.apply();
                state.installNavigationHooks();
                if (!state.resizeObserver && typeof ResizeObserver === "function") {
                    state.resizeObserver = new ResizeObserver(function () {
                        state.schedule();
                    });
                    state.apply();
                }
                if (!state.playListenerInstalled) {
                    document.addEventListener("play", function (event) {
                        var video = event.target;
                        if (
                            state.settings.stopAutoplay &&
                            video instanceof HTMLVideoElement &&
                            !video.closest("ytm-player, #player-container-id, .html5-video-player")
                        ) {
                            video.pause();
                        }
                    }, true);
                    state.playListenerInstalled = true;
                }
                if (!state.observer) {
                    state.observer = new MutationObserver(function () {
                        state.schedule();
                    });
                    state.observer.observe(document.documentElement, {
                        childList: true,
                        subtree: true,
                        characterData: true,
                        attributes: true,
                        attributeFilter: ["href", "aria-label", "role", "autoplay", "class"]
                    });
                }
            }
        };
        window.__ZEROSCROLL_YOUTUBE_FILTER__ = state;
    }

    state.settings = settings;
    state.install();
})();
