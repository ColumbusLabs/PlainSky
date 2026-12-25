import SwiftUI

struct RadarPreviewCard: View {
    @Environment(WeatherStore.self) private var store

    let location: WeatherLocation
    let availability: WeatherProductAvailability
    var onOpen: (() -> Void)?

    @State private var loadState: LoadState = .idle

    private let radarProvider = NOAARadarProvider(capabilitiesCache: .shared)

    private enum LoadState: Equatable {
        case idle
        case loading
        case loaded(RadarFrame)
        case unavailable(String)
    }

    private struct TaskKey: Equatable {
        let locationKey: WeatherRequestLocationKey
        let isHoldingReveal: Bool
        let availability: WeatherProductAvailability
    }

    private var taskKey: TaskKey {
        TaskKey(
            locationKey: WeatherRequestLocationKey(location),
            isHoldingReveal: store.isHoldingReveal,
            availability: availability
        )
    }

    private var subtitle: String {
        if unavailableMessage != nil {
            return "Radar preview unavailable"
        }
        if store.isHoldingReveal || availability.isLoading || loadState == .loading || loadState == .idle {
            return "Loading latest radar…"
        }
        return "See what's happening near you"
    }

    private var unavailableMessage: String? {
        if let message = availability.message {
            return message
        }
        if case let .unavailable(message) = loadState {
            return message
        }
        return nil
    }

    private var loadedFrame: RadarFrame? {
        guard !store.isHoldingReveal, availability.message == nil else { return nil }
        if case let .loaded(frame) = loadState {
            return frame
        }
        return nil
    }

    var body: some View {
        Button {
            onOpen?()
        } label: {
            WeatherCard(padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(
                        title: "Live Radar",
                        subtitle: subtitle,
                        showsChevron: onOpen != nil
                    )
                    .padding(.horizontal, 4)
                    .padding(.top, 2)

                    previewContent
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(onOpen == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(onOpen == nil ? "" : "Opens the full radar map")
        .task(id: taskKey) {
            await loadLatestFrame()
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        if let frame = loadedFrame {
            RadarMapView(
                location: location,
                frames: [frame],
                selectedFrameID: frame.id,
                recenterToken: 0,
                isInteractive: false,
                regionMeters: 220_000
            )
            .frame(height: 150)
            .allowsHitTesting(false)
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(WeatherTheme.accent)
                        .frame(width: 6, height: 6)

                    Text("Live · \(WeatherFormatters.hour(frame.timestamp))")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(WeatherTheme.primaryText)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .weatherSurface(cornerRadius: 999)
                .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: WeatherTheme.smallRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: WeatherTheme.smallRadius, style: .continuous)
                    .strokeBorder(WeatherTheme.insetStroke, lineWidth: 1)
            }
        } else if let message = unavailableMessage {
            VStack(spacing: 8) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(WeatherTheme.accent)
                    .accessibilityHidden(true)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 150)
            .weatherInsetSurface()
        } else {
            VStack(spacing: 8) {
                if !store.isHoldingReveal {
                    ProgressView()
                        .controlSize(.small)
                }

                Text("Loading latest radar…")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(WeatherTheme.secondaryText)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 150)
            .weatherInsetSurface()
        }
    }

    private var accessibilityLabel: String {
        if let frame = loadedFrame {
            return "Live radar for \(location.displayName), updated \(WeatherFormatters.hour(frame.timestamp))"
        }
        if let message = unavailableMessage {
            return "Radar preview unavailable for \(location.displayName). \(message)"
        }
        return "Live radar for \(location.displayName), loading"
    }

    @MainActor
    private func loadLatestFrame() async {
        guard !store.isHoldingReveal else {
            loadState = .idle
            return
        }

        if let message = availability.message {
            loadState = .unavailable(message)
            return
        }

        if availability.isLoading {
            loadState = .loading
            return
        }

        loadState = .loading

        do {
            let frames = try await radarProvider.frames(for: location)
            guard !Task.isCancelled else { return }
            if let latest = frames.max(by: { $0.timestamp < $1.timestamp }) {
                loadState = .loaded(latest)
            } else {
                loadState = .unavailable("No recent radar scans were returned.")
            }
        } catch {
            guard !Task.isCancelled else { return }
            loadState = .unavailable("Latest radar imagery could not be loaded.")
        }
    }
}
