import SwiftUI

struct AlertsView: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        let alertsState = store.alerts
        let activeAlerts = alertsState.value ?? []
        let showsRefreshError = store.lastRefreshError != nil
            && (alertsState.isLoading || alertsState.message != store.lastRefreshError)

        ZStack {
            WeatherBackdrop(style: .current(for: store))

            ScrollView {
                LazyVStack(spacing: 14) {
                    if showsRefreshError {
                        RefreshErrorBanner()
                    }

                    if alertsState.isLoading {
                        checkingState
                    } else if let message = alertsState.message {
                        WeatherUnavailableCard(
                            title: "Alert status unavailable",
                            message: message,
                            icon: "exclamationmark.shield.fill"
                        )
                    } else if activeAlerts.isEmpty {
                        emptyState
                    } else {
                        activeAlertHeader(count: activeAlerts.count)

                        ForEach(activeAlerts) { alert in
                            NavigationLink {
                                AlertDetailView(alert: alert)
                            } label: {
                                AlertBanner(alert: alert, showsHeadline: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, WeatherTheme.horizontalPadding)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await store.refresh()
            }
        }
        .navigationTitle("Alerts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
    }

    private func activeAlertHeader(count: Int) -> some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 7) {
                Label(
                    "\(count) active \(count == 1 ? "alert" : "alerts")",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.headline)
                .foregroundStyle(WeatherTheme.primaryText)

                Text(store.location.displayName)
                    .font(.subheadline)
                    .foregroundStyle(WeatherTheme.secondaryText)

                Text("Official National Weather Service products are shown without rewriting their hazard instructions.")
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.tertiaryText)
                    .padding(.top, 2)
            }
        }
    }

    private var checkingState: some View {
        WeatherCard {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                    .tint(WeatherTheme.accent)

                Text("Checking for active alerts")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(WeatherTheme.primaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
        }
    }

    private var emptyState: some View {
        WeatherCard {
            VStack(spacing: 16) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(WeatherTheme.accent)
                    .accessibilityHidden(true)

                VStack(spacing: 6) {
                    Text("No active alerts")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(WeatherTheme.primaryText)

                    Text("The latest successful National Weather Service alert check returned no active alerts for \(store.location.displayName).")
                        .font(.subheadline)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .multilineTextAlignment(.center)
                }

                Text("Provider failures are shown as unavailable and are never converted into an all-clear.")
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.tertiaryText)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)
        }
    }
}
