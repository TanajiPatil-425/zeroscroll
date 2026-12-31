import Combine
import Foundation

enum PlatformTab: String, CaseIterable, Identifiable {
    case youtube
    case instagram
    case settings

    var id: Self { self }

    var title: String {
        switch self {
        case .youtube: "YouTube"
        case .instagram: "Instagram"
        case .settings: "Focus"
        }
    }

    var systemImage: String {
        switch self {
        case .youtube: "play.rectangle.fill"
        case .instagram: "camera.fill"
        case .settings: "slider.horizontal.3"
        }
    }
}

enum UsageGuardrailLevel {
    case normal
    case amber
    case red
}

enum YouTubeStartPage: String, CaseIterable, Identifiable {
    case subscriptions = "https://m.youtube.com/feed/subscriptions"
    case search = "https://m.youtube.com/results"
    case home = "https://m.youtube.com"

    var id: Self { self }

    var label: String {
        switch self {
        case .subscriptions: "Subscriptions"
        case .search: "Search"
        case .home: "Home"
        }
    }
}

enum InstagramStartPage: String, CaseIterable, Identifiable {
    case dms = "https://www.instagram.com/direct/inbox/"
    case following = "https://www.instagram.com/?variant=following"
    case home = "https://www.instagram.com"

    var id: Self { self }

    var label: String {
        switch self {
        case .dms: "Messages"
        case .following: "Following"
        case .home: "Home"
        }
    }
}

struct FilterHealthStatus: Equatable {
    let version: Int
    let hiddenCount: Int
    let navSlots: Int
    let timestamp: Date

    func summary(at date: Date = Date()) -> String {
        let age = date.timeIntervalSince(timestamp)
        guard age >= 0, age < 5 * 60 else { return "Stale" }
        let ageDescription = age < 60 ? "just now" : "\(Int(age / 60))m ago"
        return "Active • \(navSlots) slots • \(ageDescription)"
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var selectedTab: PlatformTab = .youtube

    @Published private(set) var hideShorts = true
    @Published var hideYTRecommendations = true {
        didSet { defaults.set(hideYTRecommendations, forKey: Keys.hideYTRecommendations) }
    }
    @Published var hideYTComments = false {
        didSet { defaults.set(hideYTComments, forKey: Keys.hideYTComments) }
    }
    @Published var blockYTAds = true {
        didSet { defaults.set(blockYTAds, forKey: Keys.blockYTAds) }
    }
    @Published var blockEndScreens = true {
        didSet { defaults.set(blockEndScreens, forKey: Keys.blockEndScreens) }
    }
    @Published var stopAutoplay = true {
        didSet { defaults.set(stopAutoplay, forKey: Keys.stopAutoplay) }
    }
    @Published var ytGrayscale = false {
        didSet { defaults.set(ytGrayscale, forKey: Keys.ytGrayscale) }
    }

    @Published var ytStartPage: YouTubeStartPage = .subscriptions
    @Published var preferredYTStartPage: YouTubeStartPage = .subscriptions {
        didSet {
            defaults.set(preferredYTStartPage.rawValue, forKey: Keys.ytStartPage)
            ytStartPage = preferredYTStartPage
        }
    }

    @Published private(set) var hideReels = true
    @Published var blockIGAds = true {
        didSet { defaults.set(blockIGAds, forKey: Keys.blockIGAds) }
    }
    @Published var hideIGStories = false {
        didSet { defaults.set(hideIGStories, forKey: Keys.hideIGStories) }
    }
    @Published var hideIGComments = false {
        didSet { defaults.set(hideIGComments, forKey: Keys.hideIGComments) }
    }
    @Published var hideIGHomeFeed = false {
        didSet { defaults.set(hideIGHomeFeed, forKey: Keys.hideIGHomeFeed) }
    }
    @Published var hideIGReposts = false {
        didSet { defaults.set(hideIGReposts, forKey: Keys.hideIGReposts) }
    }
    @Published var hideIGExplore = true {
        didSet { defaults.set(hideIGExplore, forKey: Keys.hideIGExplore) }
    }
    @Published var hideIGSuggested = true {
        didSet { defaults.set(hideIGSuggested, forKey: Keys.hideIGSuggested) }
    }
    @Published var igStartPage: InstagramStartPage = .dms
    @Published var preferredIGStartPage: InstagramStartPage = .dms {
        didSet {
            defaults.set(preferredIGStartPage.rawValue, forKey: Keys.igStartPage)
            igStartPage = preferredIGStartPage
        }
    }

    @Published var intentionalEntryGateEnabled = false {
        didSet {
            defaults.set(intentionalEntryGateEnabled, forKey: Keys.intentionalEntryGateEnabled)
            if !intentionalEntryGateEnabled {
                isIntentionalEntryGatePresented = false
            }
        }
    }
    @Published var sessionCapMinutes = 20 {
        didSet { defaults.set(sessionCapMinutes, forKey: Keys.sessionCapMinutes) }
    }
    @Published var sleepModeEnabled = false {
        didSet { defaults.set(sleepModeEnabled, forKey: Keys.sleepModeEnabled) }
    }
    @Published var sleepStartHour = 22 {
        didSet { defaults.set(sleepStartHour, forKey: Keys.sleepStartHour) }
    }
    @Published var sleepEndHour = 7 {
        didSet { defaults.set(sleepEndHour, forKey: Keys.sleepEndHour) }
    }
    @Published var hardModeEnabled = false {
        didSet { defaults.set(hardModeEnabled, forKey: Keys.hardModeEnabled) }
    }

    @Published var ytSecondsToday = 0 {
        didSet { defaults.set(ytSecondsToday, forKey: Keys.ytSecondsToday) }
    }
    @Published var igSecondsToday = 0 {
        didSet { defaults.set(igSecondsToday, forKey: Keys.igSecondsToday) }
    }
    @Published private(set) var youtubeFilterStatus: FilterHealthStatus? = nil
    @Published private(set) var instagramFilterStatus: FilterHealthStatus? = nil
    @Published private(set) var sideloadRefreshDate = Date()

    private let defaults: UserDefaults
    private var usageTimer: Timer?
    private var hasActivated = false
    private var inactiveSince: Date?
    @Published private var dismissedGuardrailPlatforms = Set<PlatformTab>()
    @Published private var guardrailSnoozedUntil: [PlatformTab: Date] = [:]
    @Published private(set) var isSessionActive = false
    @Published private(set) var isIntentionalEntryGatePresented = false
    @Published private(set) var intentionalEntryGateCountdown = 3
    @Published private(set) var intentionalEntryGateGeneration = 0

    var isSleepModeActive: Bool {
        guard sleepModeEnabled else { return false }

        let hour = Calendar.current.component(.hour, from: Date())
        if sleepStartHour < sleepEndHour {
            return hour >= sleepStartHour && hour < sleepEndHour
        }
        return hour >= sleepStartHour || hour < sleepEndHour
    }

    var hardModeLocksActive: Bool {
        hardModeEnabled && isSessionActive
    }

    var activeUsageGuardrailLevel: UsageGuardrailLevel {
        guard let seconds = activePlatformUsageSeconds else { return .normal }
        if seconds >= 15 * 60 { return .red }
        if seconds >= 10 * 60 { return .amber }
        return .normal
    }

    var guardrailPromptPlatform: PlatformTab? {
        guard let platform = activeWebPlatform,
              (activePlatformUsageSeconds ?? 0) >= 15 * 60,
              !dismissedGuardrailPlatforms.contains(platform),
              (guardrailSnoozedUntil[platform] ?? .distantPast) <= Date()
        else {
            return nil
        }
        return platform
    }

    var activeWebPlatform: PlatformTab? {
        switch selectedTab {
        case .youtube, .instagram: selectedTab
        case .settings: nil
        }
    }

    private var activePlatformUsageSeconds: Int? {
        switch selectedTab {
        case .youtube: ytSecondsToday
        case .instagram: igSecondsToday
        case .settings: nil
        }
    }

    var isIntentionalEntryGateReady: Bool {
        intentionalEntryGateCountdown == 0
    }

    var daysSinceSideloadRefresh: Int {
        max(0, Calendar.current.dateComponents(
            [.day],
            from: sideloadRefreshDate,
            to: Date()
        ).day ?? 0)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let marketingVersion =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let buildVersion = "\(marketingVersion)-\(buildNumber)"
        if defaults.string(forKey: Keys.sideloadBuildVersion) != buildVersion ||
            defaults.object(forKey: Keys.sideloadRefreshDate) == nil {
            defaults.set(buildVersion, forKey: Keys.sideloadBuildVersion)
            defaults.set(Date(), forKey: Keys.sideloadRefreshDate)
        }
        sideloadRefreshDate = defaults.object(forKey: Keys.sideloadRefreshDate) as? Date ?? Date()

        hideYTRecommendations = defaults.object(forKey: Keys.hideYTRecommendations) as? Bool ?? true
        hideYTComments = defaults.object(forKey: Keys.hideYTComments) as? Bool ?? false
        blockYTAds = defaults.object(forKey: Keys.blockYTAds) as? Bool ?? true
        blockEndScreens = defaults.object(forKey: Keys.blockEndScreens) as? Bool ?? true
        stopAutoplay = defaults.object(forKey: Keys.stopAutoplay) as? Bool ?? true
        ytGrayscale = defaults.object(forKey: Keys.ytGrayscale) as? Bool ?? false
        let savedYTStartPage = defaults.string(forKey: Keys.ytStartPage)
            .flatMap(YouTubeStartPage.init(rawValue:)) ?? .subscriptions
        ytStartPage = savedYTStartPage
        preferredYTStartPage = savedYTStartPage

        blockIGAds = defaults.object(forKey: Keys.blockIGAds) as? Bool ?? true
        hideIGStories = defaults.object(forKey: Keys.hideIGStories) as? Bool ?? false
        hideIGComments = defaults.object(forKey: Keys.hideIGComments) as? Bool ?? false
        hideIGHomeFeed = defaults.object(forKey: Keys.hideIGHomeFeed) as? Bool ?? false
        hideIGReposts = defaults.object(forKey: Keys.hideIGReposts) as? Bool ?? false
        hideIGExplore = defaults.object(forKey: Keys.hideIGExplore) as? Bool ?? true
        hideIGSuggested = defaults.object(forKey: Keys.hideIGSuggested) as? Bool ?? true
        let savedIGStartPage = defaults.string(forKey: Keys.igStartPage)
            .flatMap(InstagramStartPage.init(rawValue:)) ?? .dms
        igStartPage = savedIGStartPage
        preferredIGStartPage = savedIGStartPage

        intentionalEntryGateEnabled =
            defaults.object(forKey: Keys.intentionalEntryGateEnabled) as? Bool ?? false
        sessionCapMinutes = defaults.object(forKey: Keys.sessionCapMinutes) as? Int ?? 20
        sleepModeEnabled = defaults.object(forKey: Keys.sleepModeEnabled) as? Bool ?? false
        sleepStartHour = defaults.object(forKey: Keys.sleepStartHour) as? Int ?? 22
        sleepEndHour = defaults.object(forKey: Keys.sleepEndHour) as? Int ?? 7
        hardModeEnabled = defaults.object(forKey: Keys.hardModeEnabled) as? Bool ?? false

        let today = Self.todayIdentifier()
        if defaults.string(forKey: Keys.usageDate) == today {
            ytSecondsToday = defaults.integer(forKey: Keys.ytSecondsToday)
            igSecondsToday = defaults.integer(forKey: Keys.igSecondsToday)
        } else {
            ytSecondsToday = 0
            igSecondsToday = 0
            defaults.set(today, forKey: Keys.usageDate)
            defaults.set(0, forKey: Keys.ytSecondsToday)
            defaults.set(0, forKey: Keys.igSecondsToday)
        }
    }

    func recordFilterStatus(
        platform: PlatformTab,
        version: Int,
        hiddenCount: Int,
        navSlots: Int,
        timestamp: Date
    ) {
        let status = FilterHealthStatus(
            version: version,
            hiddenCount: max(0, hiddenCount),
            navSlots: max(0, navSlots),
            timestamp: timestamp
        )
        switch platform {
        case .youtube:
            youtubeFilterStatus = status
        case .instagram:
            instagramFilterStatus = status
        case .settings:
            break
        }
    }

    func resetSideloadRefreshDate() {
        sideloadRefreshDate = Date()
        defaults.set(sideloadRefreshDate, forKey: Keys.sideloadRefreshDate)
    }

    func startTracking() {
        guard usageTimer == nil else { return }
        let now = Date()
        let shouldPresentEntryGate = intentionalEntryGateEnabled &&
            (!hasActivated || inactiveSince.map { now.timeIntervalSince($0) >= 15 * 60 } == true)
        hasActivated = true
        inactiveSince = nil
        if shouldPresentEntryGate {
            presentIntentionalEntryGate()
        }
        isSessionActive = true
        usageTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.recordUsageSecond()
            }
        }
    }

    func stopTracking() {
        if usageTimer != nil {
            inactiveSince = Date()
            dismissedGuardrailPlatforms.removeAll()
        }
        usageTimer?.invalidate()
        usageTimer = nil
        isSessionActive = false
    }

    func dismissGuardrail(for platform: PlatformTab) {
        dismissedGuardrailPlatforms.insert(platform)
    }

    func snoozeGuardrail(for platform: PlatformTab) {
        guardrailSnoozedUntil[platform] = Date().addingTimeInterval(60 * 60)
    }

    func presentIntentionalEntryGate() {
        guard intentionalEntryGateEnabled else { return }
        isIntentionalEntryGatePresented = true
        intentionalEntryGateCountdown = 3
        intentionalEntryGateGeneration += 1
    }

    func updateIntentionalEntryGateCountdown(_ seconds: Int) {
        intentionalEntryGateCountdown = max(0, seconds)
    }

    func dismissIntentionalEntryGate() {
        isIntentionalEntryGatePresented = false
    }

    func resetTodayUsage() {
        ytSecondsToday = 0
        igSecondsToday = 0
        defaults.set(Self.todayIdentifier(), forKey: Keys.usageDate)
    }

    func formattedMinutes(for tab: PlatformTab) -> String {
        let seconds: Int
        switch tab {
        case .youtube: seconds = ytSecondsToday
        case .instagram: seconds = igSecondsToday
        case .settings: seconds = 0
        }
        return "\(seconds / 60)m"
    }

    private func recordUsageSecond() {
        let today = Self.todayIdentifier()
        if defaults.string(forKey: Keys.usageDate) != today {
            resetTodayUsage()
        }

        switch selectedTab {
        case .youtube:
            ytSecondsToday += 1
        case .instagram:
            igSecondsToday += 1
        case .settings:
            break
        }
    }

    private static func todayIdentifier() -> String {
        let components = Calendar.current.dateComponents([.era, .year, .month, .day], from: Date())
        return "\(components.era ?? 1)-\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }

    private enum Keys {
        static let hideYTRecommendations = "hideYTRecommendations"
        static let hideYTComments = "hideYTComments"
        static let blockYTAds = "blockYTAds"
        static let blockEndScreens = "blockEndScreens"
        static let stopAutoplay = "stopAutoplay"
        static let ytGrayscale = "ytGrayscale"
        static let ytStartPage = "ytStartPage"
        static let blockIGAds = "blockIGAds"
        static let hideIGStories = "hideIGStories"
        static let hideIGComments = "hideIGComments"
        static let hideIGHomeFeed = "hideIGHomeFeed"
        static let hideIGReposts = "hideIGReposts"
        static let hideIGExplore = "hideIGExplore"
        static let hideIGSuggested = "hideIGSuggested"
        static let igStartPage = "igStartPage"
        static let sessionCapMinutes = "sessionCapMinutes"
        static let sleepModeEnabled = "sleepModeEnabled"
        static let sleepStartHour = "sleepStartHour"
        static let sleepEndHour = "sleepEndHour"
        static let hardModeEnabled = "hardModeEnabled"
        static let ytSecondsToday = "ytSecondsToday"
        static let igSecondsToday = "igSecondsToday"
        static let usageDate = "usageDate"
        static let sideloadBuildVersion = "sideloadBuildVersion"
        static let sideloadRefreshDate = "sideloadRefreshDate"
        static let intentionalEntryGateEnabled = "intentionalEntryGateEnabled"
    }
}
