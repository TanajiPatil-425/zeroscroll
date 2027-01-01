package com.zeroscroll.android

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.time.LocalDate
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import kotlin.reflect.KProperty

enum class PlatformTab { YOUTUBE, INSTAGRAM, FOCUS }

enum class YouTubeStartPage(val url: String, val label: String) {
    SUBSCRIPTIONS("https://m.youtube.com/feed/subscriptions", "Subscriptions"),
    SEARCH("https://m.youtube.com/results", "Search"),
    HOME("https://m.youtube.com", "Home")
}

enum class InstagramStartPage(val url: String, val label: String) {
    MESSAGES("https://www.instagram.com/direct/inbox/", "Messages"),
    FOLLOWING("https://www.instagram.com/?variant=following", "Following"),
    HOME("https://www.instagram.com", "Home")
}

data class NavigationRequest(val id: Long, val platform: PlatformTab, val url: String)
data class FilterDiagnostic(val hiddenCount: Int, val navSlots: Int, val timestamp: Long)

class AppState(context: Context) {
    private val appContext = context.applicationContext
    private val preferences = appContext.getSharedPreferences("zeroscroll", Context.MODE_PRIVATE)
    private val handler = Handler(Looper.getMainLooper())
    private var usageRunnable: Runnable? = null
    private var activatedBefore = false
    private var inactiveSince = 0L
    private var bypassEntryGateOnResume = false
    private var nextNavigationId = 0L
    private val dismissedGuardrails = mutableSetOf<PlatformTab>()
    private val webViews = mutableMapOf<PlatformTab, CleanWebViewClientView>()
    private val currentWebHosts = ConcurrentHashMap<PlatformTab, String>()
    private var guardrailRevision by mutableIntStateOf(0)

    var selectedTab by mutableStateOf(PlatformTab.YOUTUBE)
        private set
    var lastActivePlatform by mutableStateOf(PlatformTab.YOUTUBE)
        private set
    val activeWebPlatform: PlatformTab
        get() = if (selectedTab == PlatformTab.FOCUS) lastActivePlatform else selectedTab

    val hideShorts: Boolean = true
    val hideReels: Boolean = true
    var filterSettingsRevision by mutableIntStateOf(0)
        private set
    val loadErrorMessages = mutableStateMapOf<PlatformTab, String>()

    var hideYTRecommendations: Boolean by BooleanPreference(preferences, "hideYTRecommendations", true) {
        _: Boolean -> filtersChanged()
    }
    var hideYTComments: Boolean by BooleanPreference(preferences, "hideYTComments", false) {
        _: Boolean -> filtersChanged()
    }
    var blockYTAds: Boolean by BooleanPreference(preferences, "blockYTAds", true) {
        _: Boolean -> filtersChanged()
    }
    var blockEndScreens: Boolean by BooleanPreference(preferences, "blockEndScreens", true) {
        _: Boolean -> filtersChanged()
    }
    var stopAutoplay: Boolean by BooleanPreference(preferences, "stopAutoplay", true) {
        _: Boolean -> filtersChanged()
    }
    var ytGrayscale: Boolean by BooleanPreference(preferences, "ytGrayscale", false) {
        _: Boolean -> filtersChanged()
    }

    var blockIGAds: Boolean by BooleanPreference(preferences, "blockIGAds", true) {
        _: Boolean -> filtersChanged()
    }
    var hideIGStories: Boolean by BooleanPreference(preferences, "hideIGStories", false) {
        _: Boolean -> filtersChanged()
    }
    var hideIGComments: Boolean by BooleanPreference(preferences, "hideIGComments", false) {
        _: Boolean -> filtersChanged()
    }
    var hideIGHomeFeed: Boolean by BooleanPreference(preferences, "hideIGHomeFeed", false) {
        _: Boolean -> filtersChanged()
    }
    var hideIGReposts: Boolean by BooleanPreference(preferences, "hideIGReposts", false) {
        _: Boolean -> filtersChanged()
    }
    var hideIGExplore: Boolean by BooleanPreference(preferences, "hideIGExplore", true) {
        _: Boolean -> filtersChanged()
    }
    var hideIGSuggested: Boolean by BooleanPreference(preferences, "hideIGSuggested", true) {
        _: Boolean -> filtersChanged()
    }

    var intentionalEntryGateEnabled: Boolean by BooleanPreference(
        preferences,
        "intentionalEntryGateEnabled",
        false
    )
    var autoHideTopBarEnabled: Boolean by BooleanPreference(
        preferences,
        "autoHideTopBarEnabled",
        true
    ) { enabled: Boolean -> if (!enabled) isTopBarCollapsed = false }
    var backgroundAudioEnabled: Boolean by BooleanPreference(preferences, "backgroundAudioEnabled", true) {
        _: Boolean ->
        syncBackgroundAudioService()
    }
    var hardModeEnabled: Boolean by BooleanPreference(preferences, "hardModeEnabled", false)
    var sleepModeEnabled: Boolean by BooleanPreference(preferences, "sleepModeEnabled", false)
    var sleepStartHour: Int by IntPreference(preferences, "sleepStartHour", 22)
    var sleepEndHour: Int by IntPreference(preferences, "sleepEndHour", 7)
    var sessionCapMinutes: Int by IntPreference(preferences, "sessionCapMinutes", 20)

    var preferredYTStartPage by StringPreference(
        preferences,
        "ytStartPage",
        YouTubeStartPage.SUBSCRIPTIONS.name
    ) { value ->
        YouTubeStartPage.entries.firstOrNull { it.name == value }?.name
            ?: YouTubeStartPage.SUBSCRIPTIONS.name
    }
    var preferredIGStartPage by StringPreference(
        preferences,
        "igStartPage",
        InstagramStartPage.MESSAGES.name
    ) { value ->
        InstagramStartPage.entries.firstOrNull { it.name == value }?.name
            ?: InstagramStartPage.MESSAGES.name
    }

    var youtubeSecondsToday by mutableIntStateOf(0)
        private set
    var instagramSecondsToday by mutableIntStateOf(0)
        private set
    var isTopBarCollapsed by mutableStateOf(false)
        private set
    var gatePresented by mutableStateOf(false)
        private set
    var gateCountdown by mutableIntStateOf(3)
        private set
    var gateGeneration by mutableIntStateOf(0)
        private set
    var isSessionActive by mutableStateOf(false)
        private set
    var pendingNavigation by mutableStateOf<NavigationRequest?>(null)
        private set
    val diagnostics = mutableStateMapOf<PlatformTab, FilterDiagnostic>()
    val canGoBack = mutableStateMapOf<PlatformTab, Boolean>()
    val canGoForward = mutableStateMapOf<PlatformTab, Boolean>()
    var sideloadRefreshDate by mutableStateOf(
        preferences.getLong("sideloadRefreshDate", System.currentTimeMillis())
    )
        private set

    private val dailyUsageDate = LocalDate.now().toString()

    init {
        val savedDate = preferences.getString("usageDate", null)
        if (savedDate == dailyUsageDate) {
            youtubeSecondsToday = preferences.getInt("ytSecondsToday", 0).coerceAtLeast(0)
            instagramSecondsToday = preferences.getInt("igSecondsToday", 0).coerceAtLeast(0)
        } else {
            preferences.edit()
                .putString("usageDate", dailyUsageDate)
                .putInt("ytSecondsToday", 0)
                .putInt("igSecondsToday", 0)
                .apply()
        }
        if (!preferences.contains("sideloadRefreshDate")) {
            preferences.edit().putLong("sideloadRefreshDate", sideloadRefreshDate).apply()
        }
    }

    val activeUsageSeconds: Int
        get() = when (activeWebPlatform) {
            PlatformTab.YOUTUBE -> youtubeSecondsToday
            PlatformTab.INSTAGRAM -> instagramSecondsToday
            PlatformTab.FOCUS -> 0
        }

    val usageLevel: UsageLevel
        get() = when {
            activeUsageSeconds >= 15 * 60 -> UsageLevel.RED
            activeUsageSeconds >= 10 * 60 -> UsageLevel.AMBER
            else -> UsageLevel.NORMAL
        }

    val guardrailVisible: Boolean
        get() {
            guardrailRevision
            val platform = activeWebPlatform
            if (selectedTab == PlatformTab.FOCUS || activeUsageSeconds < 15 * 60 ||
                platform in dismissedGuardrails
            ) return false
            val until = preferences.getLong(snoozeKey(platform), 0L)
            if (until > System.currentTimeMillis()) return false
            if (until != 0L) preferences.edit().remove(snoozeKey(platform)).apply()
            return true
        }

    val daysSinceSideloadRefresh: Int
        get() = ((System.currentTimeMillis() - sideloadRefreshDate) / DAY_MILLIS)
            .toInt().coerceAtLeast(0)

    fun selectTab(tab: PlatformTab) {
        selectedTab = tab
        if (tab != PlatformTab.FOCUS) {
            lastActivePlatform = tab
            isTopBarCollapsed = false
        }
    }

    fun configuredStartUrl(platform: PlatformTab): String = when (platform) {
        PlatformTab.YOUTUBE -> YouTubeStartPage.valueOf(preferredYTStartPage).url
        PlatformTab.INSTAGRAM -> InstagramStartPage.valueOf(preferredIGStartPage).url
        PlatformTab.FOCUS -> configuredStartUrl(lastActivePlatform)
    }

    fun setYouTubeStartPage(page: YouTubeStartPage) {
        preferredYTStartPage = page.name
    }

    fun setInstagramStartPage(page: InstagramStartPage) {
        preferredIGStartPage = page.name
    }

    fun registerWebView(platform: PlatformTab, webView: CleanWebViewClientView) {
        webViews[platform] = webView
        currentWebHosts.remove(platform)
    }

    fun unregisterWebView(platform: PlatformTab, webView: CleanWebViewClientView) {
        if (webViews[platform] === webView) {
            webViews.remove(platform)
            currentWebHosts.remove(platform)
        }
    }

    fun webView(platform: PlatformTab): CleanWebViewClientView? = webViews[platform]

    fun updateWebHost(platform: PlatformTab, url: String?) {
        val host = runCatching { Uri.parse(url).host?.lowercase(Locale.ROOT) }.getOrNull()
        if (host == null) currentWebHosts.remove(platform) else currentWebHosts[platform] = host
    }

    fun hasTrustedCurrentHost(platform: PlatformTab): Boolean =
        when (platform) {
            PlatformTab.YOUTUBE ->
                currentWebHosts[platform] == "m.youtube.com" ||
                    currentWebHosts[platform] == "www.youtube.com"
            PlatformTab.INSTAGRAM -> currentWebHosts[platform] == "www.instagram.com"
            PlatformTab.FOCUS -> false
        }

    fun goBack() {
        webViews[activeWebPlatform]?.let { if (it.canGoBack()) it.goBack() }
    }

    fun goForward() {
        webViews[activeWebPlatform]?.let { if (it.canGoForward()) it.goForward() }
    }

    fun goHome(platform: PlatformTab = activeWebPlatform) {
        webViews[platform]?.loadUrl(configuredStartUrl(platform))
    }

    fun reloadClean(platform: PlatformTab = activeWebPlatform) {
        webViews[platform]?.reloadClean(configuredStartUrl(platform))
    }

    fun requestReload(platform: PlatformTab) {
        webViews[platform]?.reloadClean(configuredStartUrl(platform))
    }

    fun updateNavigation(platform: PlatformTab, back: Boolean, forward: Boolean) {
        canGoBack[platform] = back
        canGoForward[platform] = forward
    }

    fun updateTopBarCollapsed(collapsed: Boolean) {
        isTopBarCollapsed = autoHideTopBarEnabled && selectedTab != PlatformTab.FOCUS && collapsed
    }

    fun requestTransientNavigation(platform: PlatformTab, url: String) {
        selectTab(platform)
        pendingNavigation = NavigationRequest(++nextNavigationId, platform, url)
        gatePresented = false
        if (!isSessionActive) bypassEntryGateOnResume = true
    }

    fun handleIncomingDeepLink(link: Uri?) {
        if (link?.scheme?.lowercase(Locale.ROOT) != "zeroscroll" ||
            link.host?.lowercase(Locale.ROOT) != "open"
        ) return
        val parameters = link.getQueryParameters("url")
        if (parameters.size != 1) return
        val target = runCatching { Uri.parse(parameters.single()) }.getOrNull() ?: return
        val scheme = target.scheme?.lowercase(Locale.ROOT)
        val host = target.host?.lowercase(Locale.ROOT)
        if (
            (scheme != "http" && scheme != "https") ||
            target.encodedAuthority?.contains('@') == true ||
            host == null
        ) return
        val platform = when (host) {
            "youtube.com", "m.youtube.com", "www.youtube.com", "youtu.be", "music.youtube.com" ->
                PlatformTab.YOUTUBE
            "instagram.com", "www.instagram.com" -> PlatformTab.INSTAGRAM
            else -> return
        }
        requestTransientNavigation(platform, target.toString())
    }

    fun consumeNavigation(id: Long) {
        if (pendingNavigation?.id == id) pendingNavigation = null
    }

    fun startTracking() {
        if (usageRunnable != null) return
        val now = System.currentTimeMillis()
        val shouldPresentGate = intentionalEntryGateEnabled &&
            !bypassEntryGateOnResume &&
            (!activatedBefore || now - inactiveSince >= ENTRY_GATE_AWAY_MILLIS)
        bypassEntryGateOnResume = false
        activatedBefore = true
        inactiveSince = 0L
        if (shouldPresentGate) presentEntryGate()
        isSessionActive = true
        val runnable = object : Runnable {
            override fun run() {
                if (!isSessionActive) return
                recordUsageSecond()
                handler.postDelayed(this, 1_000L)
            }
        }
        usageRunnable = runnable
        handler.postDelayed(runnable, 1_000L)
    }

    fun stopTracking() {
        if (usageRunnable != null) {
            inactiveSince = System.currentTimeMillis()
            dismissedGuardrails.clear()
        }
        usageRunnable?.let(handler::removeCallbacks)
        usageRunnable = null
        isSessionActive = false
    }

    fun presentEntryGate() {
        if (!intentionalEntryGateEnabled) return
        gateCountdown = 3
        gatePresented = true
        gateGeneration += 1
    }

    fun advanceEntryGateCountdown() {
        gateCountdown = (gateCountdown - 1).coerceAtLeast(0)
    }

    fun dismissEntryGate() {
        gatePresented = false
    }

    fun launchYouTubeEntry(page: YouTubeStartPage) {
        val url = page.url
        requestTransientNavigation(PlatformTab.YOUTUBE, url)
    }

    fun launchInstagramEntry(page: InstagramStartPage) {
        requestTransientNavigation(PlatformTab.INSTAGRAM, page.url)
    }

    fun dismissGuardrail() {
        dismissedGuardrails.add(activeWebPlatform)
        guardrailRevision += 1
    }

    fun snoozeGuardrail() {
        preferences.edit()
            .putLong(snoozeKey(activeWebPlatform), System.currentTimeMillis() + SNOOZE_MILLIS)
            .apply()
        guardrailRevision += 1
    }

    fun switchAppFromGuardrail() {
        dismissGuardrail()
        selectTab(if (activeWebPlatform == PlatformTab.YOUTUBE) {
            PlatformTab.INSTAGRAM
        } else {
            PlatformTab.YOUTUBE
        })
    }

    fun recordDiagnostic(platform: PlatformTab, hiddenCount: Int, navSlots: Int, timestamp: Long) {
        if (platform == PlatformTab.FOCUS) return
        diagnostics[platform] = FilterDiagnostic(
            hiddenCount.coerceAtLeast(0),
            navSlots.coerceAtLeast(0),
            timestamp
        )
    }

    fun resetTodayUsage() {
        youtubeSecondsToday = 0
        instagramSecondsToday = 0
        preferences.edit()
            .putString("usageDate", LocalDate.now().toString())
            .putInt("ytSecondsToday", 0)
            .putInt("igSecondsToday", 0)
            .apply()
    }

    fun formattedMinutes(platform: PlatformTab): String {
        val seconds = when (platform) {
            PlatformTab.YOUTUBE -> youtubeSecondsToday
            PlatformTab.INSTAGRAM -> instagramSecondsToday
            PlatformTab.FOCUS -> 0
        }
        return "${seconds / 60}m"
    }

    fun resetSideloadRefresh() {
        sideloadRefreshDate = System.currentTimeMillis()
        preferences.edit().putLong("sideloadRefreshDate", sideloadRefreshDate).apply()
    }

    fun isPlatformLocked(platform: PlatformTab): Boolean {
        if (sleepModeEnabled && isSleepModeActive()) return true
        return sessionCapMinutes > 0 && usageFor(platform) >= sessionCapMinutes * 60
    }

    fun isHardModeToggleDisabled(enabled: Boolean): Boolean = hardModeEnabled && isSessionActive && enabled

    fun syncBackgroundAudioService() {
        val intent = Intent(appContext, MediaKeepAliveService::class.java)
        if (backgroundAudioEnabled) {
            appContext.startForegroundService(intent)
        } else {
            appContext.stopService(intent)
        }
    }

    private fun usageFor(platform: PlatformTab): Int = when (platform) {
        PlatformTab.YOUTUBE -> youtubeSecondsToday
        PlatformTab.INSTAGRAM -> instagramSecondsToday
        PlatformTab.FOCUS -> 0
    }

    private fun recordUsageSecond() {
        val today = LocalDate.now().toString()
        if (preferences.getString("usageDate", null) != today) resetTodayUsage()
        when (selectedTab) {
            PlatformTab.YOUTUBE -> {
                youtubeSecondsToday += 1
                preferences.edit().putInt("ytSecondsToday", youtubeSecondsToday).apply()
            }
            PlatformTab.INSTAGRAM -> {
                instagramSecondsToday += 1
                preferences.edit().putInt("igSecondsToday", instagramSecondsToday).apply()
            }
            PlatformTab.FOCUS -> Unit
        }
    }

    private fun filtersChanged() {
        filterSettingsRevision += 1
    }

    private fun isSleepModeActive(): Boolean {
        if (!sleepModeEnabled) return false
        val hour = java.time.LocalTime.now().hour
        return if (sleepStartHour < sleepEndHour) {
            hour >= sleepStartHour && hour < sleepEndHour
        } else {
            hour >= sleepStartHour || hour < sleepEndHour
        }
    }

    private fun snoozeKey(platform: PlatformTab) =
        "guardrailSnoozedUntil.${platform.name.lowercase(Locale.ROOT)}"

    private class BooleanPreference(
        private val preferences: SharedPreferences,
        private val key: String,
        default: Boolean,
        private val onChanged: ((Boolean) -> Unit)? = null
    ) : kotlin.properties.ReadWriteProperty<Any?, Boolean> {
        private val state = mutableStateOf(preferences.getBoolean(key, default))

        override fun getValue(thisRef: Any?, property: KProperty<*>): Boolean = state.value

        override fun setValue(thisRef: Any?, property: KProperty<*>, value: Boolean) {
            state.value = value
            preferences.edit().putBoolean(key, value).apply()
            onChanged?.invoke(value)
        }
    }

    private class IntPreference(
        private val preferences: SharedPreferences,
        private val key: String,
        default: Int
    ) : kotlin.properties.ReadWriteProperty<Any?, Int> {
        private val state = mutableIntStateOf(preferences.getInt(key, default))

        override fun getValue(thisRef: Any?, property: KProperty<*>): Int = state.intValue

        override fun setValue(thisRef: Any?, property: KProperty<*>, value: Int) {
            state.intValue = value
            preferences.edit().putInt(key, value).apply()
        }
    }

    private class StringPreference(
        private val preferences: SharedPreferences,
        private val key: String,
        default: String,
        private val normalize: (String) -> String
    ) : kotlin.properties.ReadWriteProperty<Any?, String> {
        private val state = mutableStateOf(normalize(preferences.getString(key, default) ?: default))

        override fun getValue(thisRef: Any?, property: KProperty<*>): String = state.value

        override fun setValue(thisRef: Any?, property: KProperty<*>, value: String) {
            val normalized = normalize(value)
            state.value = normalized
            preferences.edit().putString(key, normalized).apply()
        }
    }

    companion object {
        private const val DAY_MILLIS = 86_400_000L
        private const val ENTRY_GATE_AWAY_MILLIS = 15 * 60_000L
        private const val SNOOZE_MILLIS = 60 * 60_000L
    }
}

enum class UsageLevel { NORMAL, AMBER, RED }
