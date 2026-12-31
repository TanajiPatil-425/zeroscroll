(function () {
    if (window.location.hostname !== "www.instagram.com") return;

    var config = window.__ZEROSCROLL_CONFIG__ || {};
    var settings = {
        hideReels: typeof config.hideReels === "boolean" ? config.hideReels : true,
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
    var state = window.__ZEROSCROLL_INSTAGRAM_FILTER__;

    if (!state) {
        state = {
            observer: null,
            scheduled: false,
            waitingForDocument: false,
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
                css += [
                    'nav:has(a[href^="/direct/inbox"])',
                    '[role="navigation"]:has(a[href^="/direct/inbox"])'
                ].join(",") + "{" +
                    "display:flex!important;" +
                    "justify-content:space-around!important;" +
                    "align-items:center!important;" +
                    "gap:0!important;}";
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
            },
            schedule: function () {
                if (state.scheduled) return;
                state.scheduled = true;
                window.requestAnimationFrame(function () {
                    state.scheduled = false;
                    state.apply();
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
