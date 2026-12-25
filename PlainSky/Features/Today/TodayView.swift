import SwiftUI

struct TodayView: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        ZStack {
            TodayBackdrop()

            ScrollView {
                LazyVStack(spacing: WeatherTheme.sectionSpacing) {
                    TodayHeroSection()
                        .padding(.bottom, 10)

                    RefreshErrorBanner()
                    TodayAlertsSection()
                    TodayMinutePrecipitationSection()
                    TodayHourlySection()
                    TodayDailySection()
                    TodayRadarSection()
                    TodayMetricsSection()
                    TodayFreshnessFooter()
                }
                .padding(.horizontal, WeatherTheme.horizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await store.refresh()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct TodayBackdrop: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        WeatherBackdrop(style: .current(for: store))
    }
}

private struct TodayHeroSection: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TodayLocationHeader()

            CurrentConditionsHero(
                current: store.current,
                today: store.daily.value?.first
            )
        }
    }
}

private struct TodayAlertsSection: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        let alertsState = store.alerts
        let alerts = alertsState.value ?? []

        if alerts.isEmpty,
           !alertsState.isLoading,
           let alertMessage = alertsState.message,
           alertMessage != store.lastRefreshError {
            WeatherUnavailableCard(
                title: "Alert status unavailable",
                message: alertMessage,
                icon: "exclamationmark.shield.fill"
            )
        }

        ForEach(alerts.prefix(2)) { alert in
            NavigationLink {
                AlertDetailView(alert: alert)
            } label: {
                AlertBanner(alert: alert)
            }
            .buttonStyle(.plain)
        }

        if alerts.count > 2 {
            NavigationLink {
                AlertsView()
            } label: {
                HStack(spacing: 6) {
                    Text("View all \(alerts.count) active alerts")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WeatherTheme.accent)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WeatherTheme.accent)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 16)
                .weatherSurface(cornerRadius: WeatherTheme.smallRadius + 2)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct TodayMinutePrecipitationSection: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        let state = store.minutePrecipitation
        if let samples = state.value, !samples.isEmpty {
            NextHourPrecipitationCard(samples: samples)
        } else if state.isLoading {
            WeatherLoadingCard(title: "Checking next-hour precipitation")
        } else if let message = state.message, message != store.lastRefreshError {
            WeatherUnavailableCard(title: "Next-hour precipitation unavailable", message: message, icon: "drop.triangle")
        }
    }
}

private struct TodayHourlySection: View {
    @Environment(WeatherStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let state = store.hourly
        if state.isLoading {
            WeatherLoadingCard(title: "Loading hourly forecast")
        } else if let items = state.value, !items.isEmpty {
            // Match the furthest range offered on the Forecast tab.
            HourlyForecastStrip(
                items: Array(items.prefix(48)),
                onSeeAll: router.showHourlyForecast
            )
        } else {
            WeatherUnavailableCard(
                title: "Hourly forecast unavailable",
                message: state.message ?? "No hourly forecast data was returned.",
                icon: "clock.badge.exclamationmark"
            )
        }
    }
}

private struct TodayDailySection: View {
    @Environment(WeatherStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let state = store.daily
        if state.isLoading {
            WeatherLoadingCard(title: "Loading daily forecast")
        } else if let items = state.value, !items.isEmpty {
            DailyForecastPreview(
                items: Array(items.prefix(5)),
                onSeeAll: router.showDailyForecast
            )
        } else {
            WeatherUnavailableCard(
                title: "Daily forecast unavailable",
                message: state.message ?? "No daily forecast data was returned.",
                icon: "calendar.badge.exclamationmark"
            )
        }
    }
}

private struct TodayRadarSection: View {
    @Environment(WeatherStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        RadarPreviewCard(
            location: store.location,
            availability: store.radar.availability,
            onOpen: router.showRadar
        )
    }
}

private struct TodayMetricsSection: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        WeatherMetricsGrid(
            current: store.current,
            uvIndex: store.uvIndex,
            solar: store.solarEvents
        )
    }
}

private struct TodayFreshnessFooter: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        if let currentValue = store.current.value {
            SourceFreshnessView(
                metadata: currentValue.source,
                compact: true
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .weatherSurface(cornerRadius: 999)
            .padding(.top, 4)
        }
    }
}

private struct TodayLocationHeader: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        HStack(alignment: .top) {
            LocationMenu {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(store.location.name)
                            .font(.title.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)

                        Image(systemName: "chevron.down")
                            .font(.headline.weight(.semibold))
                            .accessibilityHidden(true)
                    }

                    if !store.location.region.isEmpty {
                        Text(store.location.region)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(WeatherTheme.heroSecondaryText)
                    }
                }
                .foregroundStyle(WeatherTheme.heroText)
                .heroTextShadow()
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                if store.isRefreshing {
                    ProgressView()
                        .tint(WeatherTheme.heroText)
                        .frame(width: 44, height: 44)
                        .accessibilityLabel("Refreshing weather")
                }

                if activeAlertCount > 0 {
                    NavigationLink {
                        AlertsView()
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(WeatherTheme.heroText)
                                .frame(width: 44, height: 44)
                                .background {
                                    Circle()
                                        .fill(Color.white.opacity(0.24))
                                        .overlay(Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 1))
                                }

                            Circle()
                                .fill(.red)
                                .frame(width: 10, height: 10)
                                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                                .offset(x: -2, y: 2)
                        }
                        .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(
                        "\(activeAlertCount) active weather \(activeAlertCount == 1 ? "alert" : "alerts")"
                    )
                }
            }
        }
        .padding(.top, 8)
    }

    /// The bell only appears when there is something to open. Alert-check
    /// failures are surfaced inline on the Today screen instead.
    private var activeAlertCount: Int {
        store.alerts.value?.count ?? 0
    }
}
