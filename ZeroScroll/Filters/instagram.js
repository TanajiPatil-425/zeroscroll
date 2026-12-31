(function () {
    if (window.location.hostname !== "www.instagram.com") return;

    var config = window.__ZEROSCROLL_CONFIG__ || {};
    var settings = {
        hideReels: true,
        hideExplore: typeof config.hideExplore === "boolean" ? config.hideExplore : true,
        hideSuggested: typeof config.hideSuggested === "boolean" ? config.hideSuggested : true,
        blockAds: typeof config.blockAds === "boolean" ? config.blockAds : true,
        hideStories: typeof config.hideStories === "boolean" ? config.hideStories : false,
        hideComments: typeof config.hideComments === "boolean" ? config.hideComments : false,
        hideHomeFeed: typeof config.hideHomeFeed === "boolean" ? config.hideHomeFeed : false,
        hideReposts: typeof config.hideReposts === "boolean" ? config.hideReposts : false
    };
    var marker = "data-zeroscroll-instagram-hidden";
    var styleId = "zeroscroll-instagram-filter-style";
    var homeFeedAttribute = "data-zeroscroll-instagram-hide-home-feed";
    var navigationSelector = [
        'nav[role="navigation"]:has(a[href^="/direct/inbox"])',
        '[role="navigation"]:has(a[href^="/direct/inbox"])',
        "footer nav",
        'footer [role="navigation"]',
        'nav:has(a[href^="/direct/inbox"])'
    ].join(",");
    var state = window.__ZEROSCROLL_INSTAGRAM_FILTER__;

    if (!state) {
        state = {
            observer: null,
            resizeObserver: null,
            observedElements: new Set(),
            scheduleTimer: null,
            waitingForDocument: false,
            navigationHooksInstalled: false,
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
                css += ':is(' + navigationSelector + ') > :is(div,a,button,li):not([' +
                    marker + '="true"])' + "{" +
                    "width:100%!important;" +
                    "min-width:0!important;" +
                    "flex:none!important;" +
                    "margin:0!important;}";
                css += '[data-zeroscroll-instagram-nav-grid="true"]{' +
                    "display:grid!important;" +
                    "grid-auto-flow:column!important;" +
                    "grid-auto-columns:minmax(0,1fr)!important;" +
                    "align-items:center!important;" +
                    "justify-items:center!important;" +
                    "width:100%!important;}";
                css += '[data-zeroscroll-instagram-nav-grid="true"] > :not([' +
                    marker + '="true"])' + "{" +
                    "width:100%!important;" +
                    "min-width:0!important;" +
                    "flex:none!important;" +
                    "margin:0!important;}";
                css += ':is(' + navigationSelector + ') a[href^="/create"],' +
                    ':is(' + navigationSelector + ') a[href^="/create/"],' +
                    ':is(' + navigationSelector + ') button[aria-label*="create" i],' +
                    ':is(' + navigationSelector + ') button[aria-label*="add" i]' +
                    "{display:none!important;}";
                if (state.settings.hideReels) {
                    css += 'a[href^="/reels"],a[href^="/reel/"]{display:none!important;}';
                }
                if (state.settings.hideExplore) {
                    css += 'a[href^="/explore"]{display:none!important;}';
                }
                if (state.settings.blockAds) {
                    css += [
                        '[aria-label*="sponsored" i]',
                        "[data-ad-preview]"
                    ].join(",") + "{display:none!important;}";
                }
                if (state.settings.hideComments) {
                    css += [
                        'ul[aria-label*="comment" i]',
                        'section[aria-label*="comment" i]',
                        '[role="dialog"][aria-label*="comment" i]',
                        '[data-testid*="comment" i]'
                    ].join(",") + "{display:none!important;}";
                }
                if (state.settings.hideHomeFeed) {
                    css += [
                        'body[' + homeFeedAttribute + '="true"] main article',
                        'body[' + homeFeedAttribute + '="true"] [role="main"] article'
                    ].join(",") + "{display:none!important;}";
                }
                if (style.textContent !== css) style.textContent = css;

                document.querySelectorAll("[" + marker + '="true"]').forEach(function (element) {
                    element.removeAttribute(marker);
                });

                function mark(element) {
                    if (element) element.setAttribute(marker, "true");
                }

                function markMatches(selector) {
                    document.querySelectorAll(selector).forEach(mark);
                }

                function itemFor(element) {
                    return element.closest(
                        "li, [role=\"tab\"], [role=\"menuitem\"], [role=\"link\"]"
                    ) || element;
                }

                function visibleNavigationSlots(navigation) {
                    var slots = new Set();
                    navigation.querySelectorAll("a, button, [role=\"tab\"], [role=\"link\"]")
                        .forEach(function (item) {
                            var slot = itemFor(item);
                            if (
                                slot.getAttribute(marker) === "true" ||
                                window.getComputedStyle(slot).display === "none"
                            ) return;
                            slots.add(slot);
                        });
                    return slots.size;
                }

                function slotListContainer(navigation) {
                    var container = navigation;
                    for (var depth = 0; depth < 5; depth += 1) {
                        var visibleChildren = Array.from(container.children).filter(function (child) {
                            return window.getComputedStyle(child).display !== "none";
                        });
                        if (visibleChildren.length !== 1) break;

                        var wrapper = visibleChildren[0];
                        var slotChildren = Array.from(wrapper.children).filter(function (child) {
                            return window.getComputedStyle(child).display !== "none" &&
                                (child.matches("a, button, li, [role='tab'], [role='link']") ||
                                    child.querySelector("a, button, [role='tab'], [role='link']"));
                        });
                        if (slotChildren.length < 2) {
                            container = wrapper;
                            continue;
                        }
                        return wrapper;
                    }
                    return null;
                }

                function labelOf(element) {
                    return (element.getAttribute("aria-label") || element.textContent || "")
                        .replace(/\s+/g, " ")
                        .trim();
                }

                function isStoryLink(link) {
                    try {
                        return /^\/stories(?:\/|$)/.test(new URL(link.href, window.location.href).pathname);
                    } catch (_) {
                        return false;
                    }
                }

                function markHeadingContainers(pattern) {
                    document.querySelectorAll("h1, h2, h3, [role=\"heading\"]").forEach(function (heading) {
                        if (!pattern.test(labelOf(heading))) return;
                        var container = heading.closest("section, [role=\"region\"], article");
                        if (!container && heading.parentElement) {
                            container = heading.parentElement.parentElement || heading.parentElement;
                        }
                        mark(container);
                    });
                }

                var body = document.body;
                if (body && state.settings.hideHomeFeed && window.location.pathname === "/") {
                    body.setAttribute(homeFeedAttribute, "true");
                } else if (body) {
                    body.removeAttribute(homeFeedAttribute);
                }

                if (state.settings.hideReels) {
                    document.querySelectorAll("a[href]").forEach(function (link) {
                        try {
                            var path = new URL(link.href, window.location.href).pathname;
                            if (/^\/reels?(?:\/|$)/.test(path)) mark(itemFor(link));
                        } catch (_) {
                            // Ignore malformed links from page content.
                        }
                    });
                    document.querySelectorAll(
                        "nav a, [role=\"navigation\"] a, [role=\"tab\"], [role=\"menuitem\"]"
                    ).forEach(function (item) {
                        if (/^reels?$/i.test(labelOf(item))) mark(itemFor(item));
                    });
                    markHeadingContainers(/^reels?$/i);
                }

                document.querySelectorAll(navigationSelector).forEach(function (navigation) {
                    navigation.querySelectorAll("a, button, [role=\"tab\"], [role=\"menuitem\"]")
                        .forEach(function (item) {
                            var label = labelOf(item);
                            var href = item.getAttribute("href") || "";
                            if (
                                /^\/create(?:\/|$)/i.test(href) ||
                                /\b(?:create|add(?: post)?|new post)\b/i.test(label)
                            ) {
                                mark(itemFor(item));
                            }
                        });
                });

                if (state.settings.hideExplore) {
                    document.querySelectorAll("a[href]").forEach(function (link) {
                        try {
                            if (/^\/explore(?:\/|$)/.test(new URL(link.href, window.location.href).pathname)) {
                                mark(itemFor(link));
                            }
                        } catch (_) {
                            // Ignore malformed links from page content.
                        }
                    });
                    document.querySelectorAll(
                        "nav a, [role=\"navigation\"] a, [role=\"tab\"], [role=\"menuitem\"]"
                    ).forEach(function (item) {
                        if (/^explore$/i.test(labelOf(item))) mark(itemFor(item));
                    });
                }

                if (state.settings.blockAds) {
                    document.querySelectorAll("article").forEach(function (article) {
                        if (/\bsponsored\b/i.test(article.innerText || article.textContent || "")) {
                            mark(article);
                        }
                    });
                    document.querySelectorAll("[aria-label]").forEach(function (element) {
                        if (/sponsored/i.test(element.getAttribute("aria-label") || "")) {
                            mark(element.closest("article, section, li") || element);
                        }
                    });
                }

                if (state.settings.hideStories) {
                    document.querySelectorAll("a[href]").forEach(function (link) {
                        if (!isStoryLink(link)) return;
                        mark(link.closest("li, [role=\"listitem\"]") || link);
                    });
                    document.querySelectorAll("ul, [role=\"list\"], [aria-label]").forEach(function (container) {
                        var label = container.getAttribute("aria-label") || "";
                        var storiesCount = Array.from(container.querySelectorAll("a[href]"))
                            .filter(isStoryLink)
                            .length;
                        var isList = container.tagName === "UL" || container.getAttribute("role") === "list";
                        if (/stories/i.test(label) || (isList && storiesCount > 1)) mark(container);
                    });
                }

                if (state.settings.hideComments) {
                    document.querySelectorAll("h1, h2, h3, [role=\"heading\"]").forEach(function (heading) {
                        if (!/^comments$/i.test(labelOf(heading))) return;
                        mark(heading.closest('[role="dialog"], section, ul') || heading.parentElement);
                    });
                    document.querySelectorAll("article [aria-label], article [data-testid]").forEach(function (element) {
                        var label = (element.getAttribute("aria-label") || "") + " " +
                            (element.getAttribute("data-testid") || "");
                        if (/comments?/i.test(label)) mark(element);
                    });
                }

                if (state.settings.hideHomeFeed && window.location.pathname === "/") {
                    markMatches("main article, [role=\"main\"] article");
                }

                if (state.settings.hideReposts) {
                    document.querySelectorAll("article").forEach(function (article) {
                        var text = article.innerText || article.textContent || "";
                        if (/\brepost(?:s|ed)?\b/i.test(text)) mark(article);
                    });
                }

                if (state.settings.hideSuggested) {
                    markHeadingContainers(
                        /^(suggested for you|suggested posts|recommended for you|because you follow|you might like)$/i
                    );
                }

                var navigationBars = document.querySelectorAll(navigationSelector);
                var observedNow = new Set(navigationBars);
                navigationBars.forEach(function (navigation) {
                    var slotList = slotListContainer(navigation);
                    if (slotList) {
                        slotList.setAttribute("data-zeroscroll-instagram-nav-grid", "true");
                        observedNow.add(slotList);
                    }
                });
                document.querySelectorAll("[data-zeroscroll-instagram-nav-grid]").forEach(function (element) {
                    if (!observedNow.has(element)) {
                        element.removeAttribute("data-zeroscroll-instagram-nav-grid");
                    }
                });
                if (state.resizeObserver) {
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
                    platform: "instagram",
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
                if (!state.observer) {
                    state.observer = new MutationObserver(function () {
                        state.schedule();
                    });
                    state.observer.observe(document.documentElement, {
                        childList: true,
                        subtree: true,
                        characterData: true,
                        attributes: true,
                        attributeFilter: ["href", "aria-label", "role", "data-testid", "data-ad-preview"]
                    });
                }
            }
        };
        window.__ZEROSCROLL_INSTAGRAM_FILTER__ = state;
    }

    state.settings = settings;
    state.install();
})();
