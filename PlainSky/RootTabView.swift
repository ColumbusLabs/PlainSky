import SwiftUI

struct RootTabView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var router = AppRouter()

    /// Longest the launch loading screen waits for weather before showing the
    /// app anyway; slower sections then fill in on screen.
    private static let revealTimeLimit: Duration = .milliseconds(1500)

    /// Simulator smoke tests pass this so the system permission prompt doesn't
    /// cover their screenshots.
    private static var skipsNotificationPrompt: Bool {
        ProcessInfo.processInfo.arguments.contains("--skip-notification-prompt")
    }

    private var selection: Binding<AppTab> {
        Binding(
            get: { router.selectedTab },
            set: { router.selectedTab = $0 }
        )
    }

    var body: some View {
        TabView(selection: selection) {
            NavigationStack {
                TodayView()
                    .toolbarColorScheme(.dark, for: .navigationBar)
            }
            .tag(AppTab.today)
            .tabItem {
                Label("Today", systemImage: "sun.max")
            }

            NavigationStack {
                ForecastView()
                    .toolbarColorScheme(.dark, for: .navigationBar)
            }
            .tag(AppTab.forecast)
            .tabItem {
                Label("Forecast", systemImage: "calendar")
            }

            NavigationStack {
                RadarView()
            }
            .tag(AppTab.radar)
            .tabItem {
                Label("Radar", systemImage: "scope")
            }

            NavigationStack {
                SettingsView()
                    .toolbarColorScheme(.dark, for: .navigationBar)
            }
            .tag(AppTab.settings)
            .tabItem {
                Label("Settings", systemImage: "gearshape")
            }
        }
        .environment(router)
        .tint(WeatherTheme.accent)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .accessibilityHidden(store.isHoldingReveal)
        .task {
            syncSharedState()
            WeatherBackgroundRefresh.schedule()
            if !Self.skipsNotificationPrompt,
               await WeatherNotifier.shared.authorizationStatus() == .notDetermined {
                await WeatherNotifier.shared.requestAuthorization()
            }
            await AlertPushRegistration.shared.registerForRemoteNotificationsIfAllowed()
        }
        .task {
            await store.refreshIfNeeded(trigger: .startup)
        }
        .onChange(of: store.savedLocations) { _, _ in syncSharedState() }
        .onChange(of: store.unitSystem) { _, _ in syncSharedState() }
        .onChange(of: store.isRefreshInFlight) { wasInFlight, isInFlight in
            guard wasInFlight, !isInFlight else { return }
            let state = store.screenState
            Task { await WeatherBackgroundRefresh.didRefresh(state) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.prepareForActive()
                Task { await AlertPushRegistration.shared.registerForRemoteNotificationsIfAllowed() }
                Task {
                    await store.refreshIfNeeded(trigger: .foreground)
                }
            } else {
                store.prepareForInactivity()
                if phase == .background {
                    WeatherBackgroundRefresh.schedule()
                }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(15))
                } catch {
                    return
                }
                if store.expireProducts() {
                    await store.refreshIfNeeded(trigger: .automatic)
                }
            }
        }
        .task(id: store.isHoldingReveal) {
            guard store.isHoldingReveal else { return }
            try? await Task.sleep(for: Self.revealTimeLimit)
            guard !Task.isCancelled else { return }
            store.releaseReveal()
        }
        .overlay {
            ZStack {
                if store.isHoldingReveal {
                    LaunchLoadingView()
                        .transition(reduceMotion ? .identity : .opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: store.isHoldingReveal)
        }
        .overlay {
            // Privacy cover for the app switcher. It matches the launch screen
            // so a cold launch or resume never flashes a different color.
            if scenePhase != .active || store.isScreenMasked {
                LaunchLoadingView(showsProgress: false)
            }
        }
    }
}

extension RootTabView {
    private func syncSharedState() {
        WeatherBackgroundRefresh.sync(
            savedLocations: store.savedLocations,
            selected: store.location,
            unitSystem: store.unitSystem
        )
        Task { await AlertPushRegistration.shared.sync() }
    }
}

#Preview {
    RootTabView()
        .environment(WeatherStore())
}
