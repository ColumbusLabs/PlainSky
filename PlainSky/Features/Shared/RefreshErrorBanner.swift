import SwiftUI

struct RefreshErrorBanner: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let message = store.lastRefreshError {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        messageGroup(message: message)
                        retryButton
                    }
                } else {
                    HStack(spacing: 12) {
                        messageGroup(message: message)
                        Spacer(minLength: 8)
                        retryButton
                    }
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

    private func messageGroup(message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
                .font(.title3)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("Weather couldn't refresh")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(WeatherTheme.primaryText)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.secondaryText)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var retryButton: some View {
        Button("Retry") {
            Task {
                await store.refresh()
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .tint(WeatherTheme.accent)
        .frame(minHeight: 44)
        .accessibilityLabel("Retry weather refresh")
    }
}
