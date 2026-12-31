import SwiftUI
import UIKit

@MainActor
struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    @State private var youtubeCanGoBack = false
    @State private var youtubeCanGoForward = false
    @State private var instagramCanGoBack = false
    @State private var instagramCanGoForward = false
    @State private var youtubeReloadToken = 0
    @State private var instagramReloadToken = 0
    @State private var lastActivePlatform: PlatformTab = .youtube
    @State private var youtubeLoadErrorMessage: String?
    @State private var instagramLoadErrorMessage: String?
    @State private var copiedPlatform: PlatformTab?
    @State private var copiedFeedbackID = UUID()
    @State private var youtubeActions: CleanWebViewActions?
    @State private var instagramActions: CleanWebViewActions?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                divider
                platformContent
            }
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack(spacing: 4) {
            HStack(spacing: 1) {
                navigationButton("Back", systemImage: "chevron.backward", enabled: currentCanGoBack) {
                    currentActions?.goBack()
                }
                navigationButton("Forward", systemImage: "chevron.forward", enabled: currentCanGoForward) {
                    currentActions?.goForward()
                }
                navigationButton("Home", systemImage: "house", enabled: activePlatform != nil) {
                    currentActions?.goHome()
                }
                navigationButton("Reload", systemImage: "arrow.clockwise", enabled: activePlatform != nil) {
                    if let activePlatform { reloadClean(activePlatform) }
                }
            }

            Rectangle()
                .fill(Color.white.opacity(0.2))
                .frame(width: 0.5, height: 22)
                .accessibilityHidden(true)

            HStack(spacing: 1) {
                ForEach([PlatformTab.youtube, .instagram, .settings]) { tab in
                    appTabButton(tab)
                }

                if let platform = activePlatform {
                    Text(copiedPlatform == platform
                         ? "Copied"
                         : "\(platform == .youtube ? "YT" : "IG") • \(appState.formattedMinutes(for: platform))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.82))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityLabel(
                            copiedPlatform == platform
                                ? "Link copied"
                                : "\(platform.title), \(appState.formattedMinutes(for: platform)) used today"
                        )
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(Color.black)
        .task(id: copiedFeedbackID) {
            guard copiedPlatform != nil else { return }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            copiedPlatform = nil
        }
    }

    private var platformContent: some View {
        ZStack {
            CleanWebView(
                platform: .youtube,
                appState: appState,
                reloadToken: youtubeReloadToken,
                canGoBack: $youtubeCanGoBack,
                canGoForward: $youtubeCanGoForward,
                loadErrorMessage: $youtubeLoadErrorMessage,
                onActions: { actions in
                    Task { @MainActor in youtubeActions = actions }
                }
            )
            .opacity(appState.selectedTab == .youtube ? 1 : 0)
            .allowsHitTesting(appState.selectedTab == .youtube)
            .accessibilityHidden(appState.selectedTab != .youtube)

            CleanWebView(
                platform: .instagram,
                appState: appState,
                reloadToken: instagramReloadToken,
                canGoBack: $instagramCanGoBack,
                canGoForward: $instagramCanGoForward,
                loadErrorMessage: $instagramLoadErrorMessage,
                onActions: { actions in
                    Task { @MainActor in instagramActions = actions }
                }
            )
            .opacity(appState.selectedTab == .instagram ? 1 : 0)
            .allowsHitTesting(appState.selectedTab == .instagram)
            .accessibilityHidden(appState.selectedTab != .instagram)

            if appState.selectedTab == .settings {
                SettingsView(onReloadClean: {
                    reloadClean(lastActivePlatform)
                })
            } else if isLocked {
                lockOverlay
            } else if appState.selectedTab == .youtube,
                      let message = youtubeLoadErrorMessage {
                loadErrorView(message) {
                    reloadClean(.youtube)
                }
            } else if appState.selectedTab == .instagram,
                      let message = instagramLoadErrorMessage {
                loadErrorView(message) {
                    reloadClean(.instagram)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    private var lockOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: appState.isSleepModeActive ? "moon.zzz.fill" : "hourglass")
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(.white.opacity(0.82))

            Text(appState.isSleepModeActive ? "Sleep mode is on" : "Daily limit reached")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            Text("Your feeds are paused for now.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.58))

            Button {
                selectTab(.settings)
            } label: {
                Text("Open Focus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .background(Color.white, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.97))
        .transition(.opacity)
        .accessibilityElement(children: .contain)
    }

    private func loadErrorView(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(.white.opacity(0.7))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
            Button(action: retry) {
                Label("Retry", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.white, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
        .background(Color.black)
    }

    @ViewBuilder
    private func appTabButton(_ tab: PlatformTab) -> some View {
        let button = Button {
            selectTab(tab)
        } label: {
            Image(systemName: tab.systemImage)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(
                    appState.selectedTab == tab ? Color.white : Color.white.opacity(0.48)
                )
                .frame(width: 36, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(appState.selectedTab == tab ? .isSelected : [])

        if appState.selectedTab == tab && tab != .settings {
            button.contextMenu {
                Button {
                    guard actions(for: tab)?.copyCurrentLink() == true else { return }
                    copiedPlatform = tab
                    copiedFeedbackID = UUID()
                } label: {
                    Label("Copy Current Link", systemImage: "doc.on.doc")
                }
                Button {
                    reloadClean(tab)
                } label: {
                    Label("Reload Clean", systemImage: "arrow.clockwise")
                }
            }
        } else {
            button
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(height: 0.5)
    }

    private var activePlatform: PlatformTab? {
        switch appState.selectedTab {
        case .youtube, .instagram:
            appState.selectedTab
        case .settings:
            nil
        }
    }

    private var currentActions: CleanWebViewActions? {
        switch appState.selectedTab {
        case .youtube: youtubeActions
        case .instagram: instagramActions
        case .settings: nil
        }
    }

    private var currentCanGoBack: Bool {
        switch appState.selectedTab {
        case .youtube: youtubeCanGoBack
        case .instagram: instagramCanGoBack
        case .settings: false
        }
    }

    private var currentCanGoForward: Bool {
        switch appState.selectedTab {
        case .youtube: youtubeCanGoForward
        case .instagram: instagramCanGoForward
        case .settings: false
        }
    }

    private var isLocked: Bool {
        guard let platform = activePlatform else { return false }
        if appState.isSleepModeActive { return true }
        guard appState.sessionCapMinutes > 0 else { return false }

        let seconds: Int
        switch platform {
        case .youtube: seconds = appState.ytSecondsToday
        case .instagram: seconds = appState.igSecondsToday
        case .settings: return false
        }
        return seconds >= appState.sessionCapMinutes * 60
    }

    private func navigationButton(
        _ label: String,
        systemImage: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.3))
                .frame(width: 36, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func selectTab(_ tab: PlatformTab) {
        guard appState.selectedTab != tab else { return }
        if tab == .youtube || tab == .instagram {
            lastActivePlatform = tab
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        appState.selectedTab = tab
    }

    private func actions(for platform: PlatformTab) -> CleanWebViewActions? {
        switch platform {
        case .youtube: youtubeActions
        case .instagram: instagramActions
        case .settings: nil
        }
    }

    private func reloadClean(_ platform: PlatformTab) {
        switch platform {
        case .youtube:
            youtubeReloadToken += 1
        case .instagram:
            instagramReloadToken += 1
        case .settings:
            reloadClean(lastActivePlatform)
        }
    }
}
