import Foundation
import SwiftUI

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage("zeroscroll.showWhyCard") private var showWhyCard = true
    @State private var sideloadRefreshWasReset = false
    let onReloadClean: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if showWhyCard {
                        whyZeroScrollCard
                    } else {
                        Button {
                            showWhyCard = true
                        } label: {
                            Label("Why ZeroScroll", systemImage: "info.circle")
                                .foregroundStyle(.white)
                        }
                    }
                }

                Section("Today") {
                    LabeledContent("YouTube", value: appState.formattedMinutes(for: .youtube))
                    LabeledContent("Instagram", value: appState.formattedMinutes(for: .instagram))

                    Button("Reset Today's Usage", role: .destructive) {
                        appState.resetTodayUsage()
                    }
                }

                Section("Browsing") {
                    Toggle("Auto-Hide Top Bar", isOn: $appState.autoHideTopBarEnabled)
                    Text("Collapse controls while scrolling.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Playback") {
                    Toggle("Background Audio", isOn: $appState.backgroundAudioEnabled)
                    Text("Keep YouTube playing when screen locks.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("YouTube") {
                    Picker("Start page", selection: $appState.preferredYTStartPage) {
                        ForEach(YouTubeStartPage.allCases) { page in
                            Text(page.label).tag(page)
                        }
                    }

                    filterToggle("Hide recommendations", isOn: $appState.hideYTRecommendations)
                    filterToggle("Hide comments", isOn: $appState.hideYTComments)
                    filterToggle("Block ads", isOn: $appState.blockYTAds)
                    filterToggle("Block end screens", isOn: $appState.blockEndScreens)
                    filterToggle("Stop feed autoplay", isOn: $appState.stopAutoplay)
                    filterToggle("Grayscale", isOn: $appState.ytGrayscale)
                }

                Section("Instagram") {
                    Picker("Start page", selection: $appState.preferredIGStartPage) {
                        ForEach(InstagramStartPage.allCases) { page in
                            Text(page.label).tag(page)
                        }
                    }

                    filterToggle("Hide Explore", isOn: $appState.hideIGExplore)
                    filterToggle("Hide suggested posts", isOn: $appState.hideIGSuggested)
                    filterToggle("Block ads", isOn: $appState.blockIGAds)
                    filterToggle("Hide Stories", isOn: $appState.hideIGStories)
                    filterToggle("Hide comments", isOn: $appState.hideIGComments)
                    filterToggle("Hide home feed", isOn: $appState.hideIGHomeFeed)
                    filterToggle("Hide reposts", isOn: $appState.hideIGReposts)
                }

                Section {
                    Toggle(
                        "Intentional Entry Gate",
                        isOn: $appState.intentionalEntryGateEnabled
                    )
                    Text("Brief pause before opening feeds, on launch or after 15 minutes away.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Toggle("Hard Mode", isOn: $appState.hardModeEnabled)
                    Text("Enabled filters stay locked during an active app session.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Stepper(value: $appState.sessionCapMinutes, in: 0...180, step: 5) {
                        HStack {
                            Text("Daily session cap")
                            Spacer()
                            Text(appState.sessionCapMinutes == 0
                                 ? "Unlimited"
                                 : "\(appState.sessionCapMinutes) min")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Toggle("Sleep mode", isOn: $appState.sleepModeEnabled)

                    Picker("Sleep starts", selection: $appState.sleepStartHour) {
                        ForEach(0..<24, id: \.self) { hour in
                            Text(hourLabel(hour)).tag(hour)
                        }
                    }

                    Picker("Sleep ends", selection: $appState.sleepEndHour) {
                        ForEach(0..<24, id: \.self) { hour in
                            Text(hourLabel(hour)).tag(hour)
                        }
                    }
                } header: {
                    Text("Focus & Sleep")
                } footer: {
                    Text("Set the session cap to 0 for unlimited access.")
                }

                Section {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        VStack(spacing: 0) {
                            LabeledContent(
                                "Instagram",
                                value: appState.instagramFilterStatus?.summary(at: context.date)
                                    ?? "Waiting for status"
                            )
                            LabeledContent(
                                "YouTube",
                                value: appState.youtubeFilterStatus?.summary(at: context.date)
                                    ?? "Waiting for status"
                            )
                        }
                    }

                    Button(action: onReloadClean) {
                        Label("Reload Clean", systemImage: "arrow.clockwise")
                    }

                    LabeledContent {
                        HStack(spacing: 8) {
                            Text("Estimate: \(appState.daysSinceSideloadRefresh) " +
                                (appState.daysSinceSideloadRefresh == 1
                                 ? "day since refresh"
                                 : "days since refresh"))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Button(sideloadRefreshWasReset ? "Refreshed Today" : "Reset") {
                                appState.resetSideloadRefreshDate()
                                sideloadRefreshWasReset = true
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .accessibilityLabel(
                                sideloadRefreshWasReset
                                    ? "Sideload refresh estimate reset today"
                                    : "Reset sideload refresh estimate to today"
                            )
                        }
                    } label: {
                        Text("Sideload Refresh")
                    }

                    Text("Estimate based on this app build; same-build re-signing is not detected " +
                         "automatically. Free Apple ID certificates commonly expire after 7 days.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("System / Diagnostics")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .tint(.white)
            .foregroundStyle(.white)
            .navigationTitle("Focus")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .background(Color.black)
    }

    private var whyZeroScrollCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("Why ZeroScroll")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    showWhyCard = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss ZeroScroll explanation")
            }

            explanationStep(
                number: "1",
                title: "Keep what matters",
                detail: "DMs and Subscriptions stay easy to reach."
            )
            explanationStep(
                number: "2",
                title: "Strip the noise",
                detail: "Filter Shorts, Reels, and ads. Hard Mode helps prevent quick bypass."
            )
        }
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
    }

    private func explanationStep(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(.black)
                .frame(width: 22, height: 22)
                .background(Color.white, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func filterToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .disabled(appState.hardModeLocksActive && isOn.wrappedValue)
    }

    private func hourLabel(_ hour: Int) -> String {
        String(format: "%02d:00", hour)
    }
}
