import SwiftUI

@main
@MainActor
struct ZeroScrollApp: App {
    @StateObject private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    appState.handleIncomingURL(url)
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    switch phase {
                    case .active:
                        appState.configureAudioSession()
                        appState.startTracking()
                    case .background, .inactive:
                        appState.configureAudioSession()
                        appState.stopTracking()
                    @unknown default:
                        appState.stopTracking()
                    }
                }
        }
    }
}
