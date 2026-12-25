import SwiftUI

struct DiagnosticsView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var sourceGroups: [(String, WeatherSourceMetadata)] {
        var groups: [(String, WeatherSourceMetadata)] = []

        if let source = store.current.validation?.source {
            groups.append(("Current conditions", source))
        }

        if let source = store.hourly.validation?.source {
            groups.append(("Hourly forecast", source))
        }

        if let source = store.daily.validation?.source {
            groups.append(("Daily forecast", source))
        }

        if let source = store.minutePrecipitation.validation?.source {
            groups.append(("Next-hour precipitation", source))
        }

        if let source = store.solarEvents.validation?.source {
            groups.append(("UV / solar", source))
        }

        return groups
    }

    var body: some View {
        ZStack {
            WeatherBackdrop(style: .calm)

            ScrollView {
                LazyVStack(spacing: 16) {
                    locationCard
                    requestStateCard
                    availabilityCard

                    ForEach(Array(sourceGroups.enumerated()), id: \.offset) { _, group in
                        DiagnosticSourceCard(title: group.0, metadata: group.1)
                    }

                    WeatherCard {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "Alert state")

                            DiagnosticValueRow(
                                label: "Loaded alerts",
                                value: store.alerts.value.map { String($0.count) } ?? "—"
                            )

                            DiagnosticValueRow(
                                label: "Last product validation",
                                value: formatted(latestValidation)
                            )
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
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
    }

    private var locationCard: some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Selected location")

                DiagnosticValueRow(
                    label: "Name",
                    value: store.location.displayName
                )
                DiagnosticValueRow(
                    label: "Latitude",
                    value: String(format: "%.5f", store.location.latitude)
                )
                DiagnosticValueRow(
                    label: "Longitude",
                    value: String(format: "%.5f", store.location.longitude)
                )
                DiagnosticValueRow(
                    label: "Current location",
                    value: store.location.isCurrentLocation ? "Yes" : "No"
                )
                DiagnosticValueRow(
                    label: "Units",
                    value: store.unitSystem.title
                )
            }
        }
    }

    private var requestStateCard: some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Repository state")

                DiagnosticValueRow(
                    label: "Mode",
                    value: AppEnvironment.dataMode.title
                )
                DiagnosticValueRow(
                    label: "Refreshing",
                    value: store.isRefreshInFlight ? "Yes" : "No"
                )
                DiagnosticValueRow(
                    label: "Last error",
                    value: store.lastRefreshError ?? "None"
                )

                Text(repositoryDescription)
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.tertiaryText)
                    .padding(.top, 3)
            }
        }
    }

    private var repositoryDescription: String {
        switch AppEnvironment.dataMode {
        case .preview:
            return "Deterministic preview data is active for validation."
        case .liveNWS:
            return "NWS observations, forecasts, alerts, and NOAA radar are live. WeatherKit supplements are disabled for this run."
        case .liveNWSWeatherKit:
            return "NWS and NOAA are live, and the app is attempting Apple WeatherKit supplements."
        }
    }

    private var availabilityCard: some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Product availability")
                    .padding(.bottom, 8)

                ForEach(Array(WeatherProduct.allCases.enumerated()), id: \.element.id) { index, product in
                    let availability = store.screenState.availability(for: product)

                    Group {
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(availabilityColor(availability))
                                        .frame(width: 7, height: 7)
                                        .accessibilityHidden(true)

                                    Text(product.displayName)
                                        .font(.caption)
                                        .foregroundStyle(WeatherTheme.secondaryText)
                                }

                                Text(availabilityLabel(availability))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(WeatherTheme.primaryText)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Circle()
                                    .fill(availabilityColor(availability))
                                    .frame(width: 7, height: 7)
                                    .accessibilityHidden(true)

                                Text(product.displayName)
                                    .font(.caption)
                                    .foregroundStyle(WeatherTheme.secondaryText)

                                Spacer(minLength: 8)

                                Text(availabilityLabel(availability))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(WeatherTheme.primaryText)
                                    .multilineTextAlignment(.trailing)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)

                    if index < WeatherProduct.allCases.count - 1 {
                        Divider()
                            .overlay(WeatherTheme.divider)
                    }
                }
            }
        }
    }

    private func availabilityLabel(_ availability: WeatherProductAvailability) -> String {
        switch availability {
        case .available:
            "Available"
        case .loading:
            "Loading"
        case .unsupported:
            "Unsupported"
        case .unavailable:
            "Unavailable"
        }
    }

    private func availabilityColor(_ availability: WeatherProductAvailability) -> Color {
        switch availability {
        case .available:
            WeatherTheme.accent
        case .loading:
            .secondary
        case .unsupported:
            .secondary
        case .unavailable:
            .orange
        }
    }

    private func formatted(_ date: Date?) -> String {
        guard let date else { return "—" }
        return date.formatted(date: .abbreviated, time: .standard)
    }

    private var latestValidation: Date? {
        [
            store.current.validation?.validatedAt,
            store.hourly.validation?.validatedAt,
            store.daily.validation?.validatedAt,
            store.alerts.validation?.validatedAt,
            store.minutePrecipitation.validation?.validatedAt,
            store.uvIndex.validation?.validatedAt,
            store.solarEvents.validation?.validatedAt
        ]
        .compactMap { $0 }
        .max()
    }
}

private struct DiagnosticSourceCard: View {
    let title: String
    let metadata: WeatherSourceMetadata

    var body: some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: title)

                DiagnosticValueRow(
                    label: "Provider",
                    value: metadata.provider.rawValue
                )
                DiagnosticValueRow(
                    label: "Product",
                    value: metadata.productName
                )
                DiagnosticValueRow(
                    label: "Source",
                    value: metadata.sourceName ?? "—"
                )
                DiagnosticValueRow(
                    label: "Observed",
                    value: formatted(metadata.observedAt)
                )
                DiagnosticValueRow(
                    label: "Issued",
                    value: formatted(metadata.issuedAt)
                )
                DiagnosticValueRow(
                    label: "Valid from",
                    value: formatted(metadata.validFrom)
                )
                DiagnosticValueRow(
                    label: "Valid to",
                    value: formatted(metadata.validTo)
                )
                DiagnosticValueRow(
                    label: "Fetched",
                    value: formatted(metadata.fetchedAt)
                )
                DiagnosticValueRow(
                    label: "Expires",
                    value: formatted(metadata.expiresAt)
                )
                DiagnosticValueRow(
                    label: "Expired",
                    value: metadata.isExpired ? "Yes" : "No"
                )
            }
        }
    }

    private func formatted(_ date: Date?) -> String {
        guard let date else { return "—" }
        return date.formatted(date: .abbreviated, time: .standard)
    }
}

private struct DiagnosticValueRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let label: String
    let value: String

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)

                    Text(value)
                        .font(.caption.monospaced())
                        .foregroundStyle(WeatherTheme.primaryText)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .frame(width: 86, alignment: .leading)

                    Spacer(minLength: 0)

                    Text(value)
                        .font(.caption.monospaced())
                        .foregroundStyle(WeatherTheme.primaryText)
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }
                .padding(.vertical, 2)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
