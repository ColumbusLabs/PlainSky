import SwiftUI
import UIKit
import UserNotifications

struct NotificationSettingsCard: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var preferences = SharedWeatherSettings().notificationPreferences
    @State private var homePlaceID = SharedWeatherSettings().homePlaceID
    @State private var status: UNAuthorizationStatus = .notDetermined

    private var isAllowed: Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    var body: some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(
                    title: "Notifications",
                    subtitle: "Official NWS alerts and next-hour precipitation"
                )

                if status == .denied {
                    permissionBanner(
                        message: "Notifications are turned off for PlainSky.",
                        action: "Open Settings"
                    ) {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                } else if status == .notDetermined {
                    permissionBanner(
                        message: "Allow notifications to get weather alerts.",
                        action: "Allow"
                    ) {
                        Task {
                            await WeatherNotifier.shared.requestAuthorization()
                            await refreshStatus()
                            await AlertPushRegistration.shared.registerForRemoteNotificationsIfAllowed()
                        }
                    }
                }

                VStack(spacing: 0) {
                    toggle(
                        "Warnings",
                        detail: "Tornado, severe thunderstorm, flash flood, and more",
                        icon: "exclamationmark.triangle.fill",
                        tint: WeatherTheme.alertSeverityColor(for: .extreme),
                        isOn: $preferences.warnings
                    )
                    divider
                    toggle(
                        "Watches",
                        detail: "Conditions favor a hazard developing",
                        icon: "eye.fill",
                        tint: WeatherTheme.alertSeverityColor(for: .severe),
                        isOn: $preferences.watches
                    )
                    divider
                    toggle(
                        "Advisories",
                        detail: "Heat, wind, dense fog, winter weather, and more",
                        icon: "info.circle.fill",
                        tint: WeatherTheme.alertSeverityColor(for: .moderate),
                        isOn: $preferences.advisories
                    )
                    divider
                    toggle(
                        "Statements",
                        detail: "Special weather statements and other notices",
                        icon: "text.bubble.fill",
                        tint: WeatherTheme.secondaryText,
                        isOn: $preferences.statements
                    )
                    divider
                    toggle(
                        "Precipitation starting",
                        detail: "\"Rain begins around 1:25 PM\"",
                        icon: "cloud.rain.fill",
                        tint: WeatherTheme.accent,
                        isOn: $preferences.precipitationStart
                    )
                }
                .disabled(!isAllowed)
                .opacity(isAllowed ? 1 : 0.55)

                placePickerRow

                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.tertiaryText)
            }
        }
        .task { await refreshStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshStatus() } }
        }
        .onChange(of: preferences) { _, newValue in
            SharedWeatherSettings().notificationPreferences = newValue
            Task { await AlertPushRegistration.shared.sync() }
        }
        .onChange(of: homePlaceID) { _, newValue in
            SharedWeatherSettings().homePlaceID = newValue
            WeatherBackgroundRefresh.sync(
                savedLocations: store.savedLocations,
                selected: store.location,
                unitSystem: store.unitSystem
            )
            Task { await AlertPushRegistration.shared.sync() }
        }
    }

    private var footnote: String {
        let hasNWSAlertCategories = preferences.warnings
            || preferences.watches
            || preferences.advisories
            || preferences.statements
        let delivery: String
        if !hasNWSAlertCategories {
            delivery = "NWS alert pushes are off because all alert categories are disabled."
        } else if SharedWeatherSettings().serverAlertsRegistered {
            delivery = "NWS alerts are pushed to this iPhone within about a minute of being issued."
        } else {
            delivery = "NWS alerts are checked when iOS lets PlainSky refresh in the background."
        }
        return "\(delivery) Precipitation notices stay on this iPhone. The alert place is rounded to about 1 km and shared with PlainSky's alert service only while an NWS alert category is enabled; turning all four categories off removes the registration when the iPhone is online. The place is also used by the home screen widget. Always follow official guidance from local authorities."
    }

    private var divider: some View {
        Divider().overlay(WeatherTheme.divider)
    }

    private func refreshStatus() async {
        status = await WeatherNotifier.shared.authorizationStatus()
    }

    @ViewBuilder
    private var placePickerRow: some View {
        let picker = Picker("Place", selection: $homePlaceID) {
            Text("Current Location").tag(UUID?.none)
            ForEach(store.savedLocations.filter { !$0.isCurrentLocation }) { location in
                Text(location.displayName).tag(Optional(location.id))
            }
        }
        .pickerStyle(.menu)
        .tint(WeatherTheme.accent)

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                Text("Place")
                    .font(.subheadline)
                    .foregroundStyle(WeatherTheme.primaryText)
                picker
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 12) {
                Text("Place")
                    .font(.subheadline)
                    .foregroundStyle(WeatherTheme.primaryText)
                Spacer(minLength: 8)
                picker
            }
        }
    }

    private func toggle(
        _ title: String,
        detail: String,
        icon: String,
        tint: Color,
        isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(tint)
                    .frame(width: 24)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WeatherTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(WeatherTheme.accent)
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private func permissionBanner(message: String, action: String, perform: @escaping () -> Void) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "bell.slash.fill")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(WeatherTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(action, action: perform)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(WeatherTheme.prominentButtonFill)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "bell.slash.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button(action, action: perform)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(WeatherTheme.prominentButtonFill)
                }
            }
        }
        .padding(12)
        .weatherInsetSurface()
    }
}
