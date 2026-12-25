import SwiftUI
import UIKit

struct OnboardingView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .largeTitle) private var emblemDiameter: CGFloat = 172
    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 78

    @Binding var hasCompletedOnboarding: Bool
    @State private var locationService = LocationService()
    @State private var showingSearch = false

    private var isLocationPermissionDenied: Bool {
        locationService.authorizationStatus == .denied
            || locationService.authorizationStatus == .restricted
    }

    var body: some View {
        ZStack {
            WeatherBackdrop(style: .clear)

            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 24) {
                        Spacer(minLength: 16)

                        heroSection

                        Spacer(minLength: 16)

                        actionsSection
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollIndicators(.hidden)
            }
        }
        .onChange(of: locationService.currentLocation) { _, newLocation in
            guard let newLocation else { return }
            store.setCurrentLocationAndRefresh(newLocation)
            hasCompletedOnboarding = true
        }
        .sheet(isPresented: $showingSearch) {
            NavigationStack {
                LocationSearchView { _ in
                    hasCompletedOnboarding = true
                }
            }
            .environment(store)
        }
    }

    private var heroSection: some View {
        let clampedEmblem = min(emblemDiameter, 210)
        let clampedIcon = min(iconSize, 96)

        return VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.20))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                    )
                    .frame(width: clampedEmblem, height: clampedEmblem)

                Image(systemName: "cloud.sun.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: clampedIcon, weight: .medium))
            }
            .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("Weather without the noise.")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(WeatherTheme.heroText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Fast forecasts, official alerts, and radar. No ads, accounts, or feed to fight through.")
                    .font(.body.weight(.medium))
                    .foregroundStyle(WeatherTheme.heroSecondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
            .heroTextShadow()
        }
    }

    private var actionsSection: some View {
        VStack(spacing: 12) {
            Button {
                locationService.requestCurrentLocation()
            } label: {
                HStack(spacing: 10) {
                    if locationService.isResolving {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "location.fill")
                            .accessibilityHidden(true)
                    }

                    Text(locationService.isResolving ? "Finding your location…" : "Use Current Location")
                        .fontWeight(.semibold)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(WeatherTheme.prominentButtonFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .foregroundStyle(.white)
            }
            .disabled(locationService.isResolving)

            Button {
                showingSearch = true
            } label: {
                Label("Search for a Place", systemImage: "magnifyingglass")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .weatherSurface(cornerRadius: 18)
                    .foregroundStyle(WeatherTheme.primaryText)
            }

            if let errorMessage = locationService.errorMessage {
                locationErrorBanner(message: errorMessage)
            }

            Text("Your selected coordinates are only used to request weather and map data.")
                .font(.caption)
                .foregroundStyle(WeatherTheme.heroSecondaryText)
                .heroTextShadow()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
    }

    private func locationErrorBanner(message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "location.slash.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)

                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(WeatherTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            if isLocationPermissionDenied,
               let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") {
                    openURL(settingsURL)
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .tint(WeatherTheme.accent)
                .frame(minHeight: 44)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .weatherSurface(cornerRadius: 18)
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.45), lineWidth: 1)
        }
    }
}
