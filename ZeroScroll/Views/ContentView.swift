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
    @State private var youtubeActions: CleanWebViewActions?
    @State private var instagramActions: CleanWebViewActions?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                if appState.selectedTab != .settings {
                    topBar
                    divider
                }

                platformContent

                divider
                tabBar
            }
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            navigationButton("Back", systemImage: "chevron.backward", enabled: currentCanGoBack) {
                currentActions?.goBack()
            }
            navigationButton("Forward", systemImage: "chevron.forward", enabled: currentCanGoForward) {
                currentActions?.goForward()
            }
            navigationButton("Home", systemImage: "house", enabled: true) {
                currentActions?.goHome()
            }
            navigationButton("Reload", systemImage: "arrow.clockwise", enabled: true) {
                if appState.selectedTab == .youtube {
                    youtubeReloadToken += 1
                } else {
                    instagramReloadToken += 1
                }
            }

            Spacer(minLength: 4)

            if let platform = activePlatform {
                Text("\(platform == .youtube ? "YT" : "IG") • \(appState.formattedMinutes(for: platform))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .accessibilityLabel(
                        "\(platform.title), \(appState.formattedMinutes(for: platform)) used today"
                    )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black)
    }

    private var platformContent: some View {
        ZStack {
            CleanWebView(
                platform: .youtube,
                appState: appState,
                reloadToken: youtubeReloadToken,
                canGoBack: $youtubeCanGoBack,
                canGoForward: $youtubeCanGoForward,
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
                onActions: { actions in
                    Task { @MainActor in instagramActions = actions }
                }
            )
            .opacity(appState.selectedTab == .instagram ? 1 : 0)
            .allowsHitTesting(appState.selectedTab == .instagram)
            .accessibilityHidden(appState.selectedTab != .instagram)

            if appState.selectedTab == .settings {
                SettingsView()
            } else if isLocked {
                lockOverlay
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

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(PlatformTab.allCases) { tab in
                Button {
                    selectTab(tab)
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 19, weight: .medium))
                        Text(tab.title)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(
                        appState.selectedTab == tab ? Color.white : Color.white.opacity(0.48)
                    )
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .padding(.vertical, 9)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(appState.selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .background(Color.black)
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
        appState.selectedTab == .youtube ? youtubeCanGoBack : instagramCanGoBack
    }

    private var currentCanGoForward: Bool {
        appState.selectedTab == .youtube ? youtubeCanGoForward : instagramCanGoForward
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
                .frame(width: 34, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func selectTab(_ tab: PlatformTab) {
        guard appState.selectedTab != tab else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        appState.selectedTab = tab
    }
}
