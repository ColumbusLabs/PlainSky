import MapKit
import SwiftUI

struct RadarView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var playback = RadarPlaybackState()
    @State private var isLoadingRadar = false
    @State private var radarError: String?
    @State private var recenterToken = 0
    @State private var recenterFeedback = 0
    @State private var headerHeight: CGFloat = 0
    @State private var controlsHeight: CGFloat = 0

    private let radarProvider = NOAARadarProvider(capabilitiesCache: .shared)
    private let forecastProvider = HRRRForecastRadarProvider()

    private var isRadarActive: Bool {
        scenePhase == .active && router.selectedTab == .radar
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                RadarMapLayer(
                    location: store.screenState.location,
                    playback: playback,
                    recenterToken: recenterToken,
                    isActive: isRadarActive,
                    legalInsets: UIEdgeInsets(
                        top: proxy.safeAreaInsets.top + headerHeight + 16,
                        left: 12,
                        bottom: proxy.safeAreaInsets.bottom + controlsHeight + 20,
                        right: 12
                    )
                )
                .ignoresSafeArea()

                VStack(spacing: WeatherTheme.sectionSpacing) {
                    RadarHeader(
                        location: store.screenState.location,
                        isLoading: isLoadingRadar,
                        recenterFeedback: recenterFeedback,
                        onRecenter: {
                            recenterToken += 1
                            recenterFeedback += 1
                        },
                        onRefresh: {
                            Task { await loadRadar() }
                        }
                    )
                    .onHeightChange { headerHeight = $0 }

                    Spacer()

                    VStack(spacing: WeatherTheme.sectionSpacing) {
                        if isLoadingRadar && playback.frames.isEmpty {
                            RadarStatusCard(
                                icon: nil,
                                title: "Loading radar",
                                message: "Finding the latest radar scans."
                            )
                        } else if let radarError, playback.frames.isEmpty {
                            RadarStatusCard(
                                icon: "antenna.radiowaves.left.and.right",
                                title: "Radar unavailable",
                                message: radarError,
                                retryAction: {
                                    Task { await loadRadar() }
                                }
                            )
                        }

                        if !playback.frames.isEmpty {
                            RadarPlaybackControls(playback: playback)
                        }
                    }
                    .onHeightChange { controlsHeight = $0 }
                }
                .padding(.horizontal, WeatherTheme.horizontalPadding)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: WeatherRequestLocationKey(store.screenState.location)) {
            recenterToken += 1
            await loadRadar()
        }
        .task(id: playback.isPlaying && isRadarActive) {
            guard playback.isPlaying && isRadarActive else { return }

            while playback.isPlaying && isRadarActive && !Task.isCancelled {
                let pause: Int
                if playback.selectedIndex == playback.frames.count - 1 {
                    pause = 1_600
                } else if playback.selectedIndex == playback.latestObservedIndex {
                    pause = 1_100
                } else {
                    pause = 600
                }
                try? await Task.sleep(for: .milliseconds(pause))

                var buffered = 0
                while !playback.isNextFrameReady && buffered < 2_500
                        && playback.isPlaying && isRadarActive && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    buffered += 100
                }

                guard playback.isPlaying && isRadarActive && !Task.isCancelled else { break }
                playback.advance()
            }
        }
        .onChange(of: isRadarActive) { _, active in
            if !active {
                playback.isPlaying = false
            }
        }
        .onChange(of: reduceMotion) { _, enabled in
            if enabled {
                playback.isPlaying = false
            }
        }
    }

    @MainActor
    private func loadRadar() async {
        playback.isPlaying = false
        isLoadingRadar = true
        radarError = nil

        let location = store.screenState.location
        let forecastProvider = forecastProvider
        let forecastTask = Task {
            (try? await forecastProvider.frames(for: location, after: nil)) ?? []
        }

        do {
            let observed = try await radarProvider.frames(for: location)
            playback.replaceFrames(observed)

            if observed.isEmpty {
                radarError = "Radar did not return any recent frames."
            }

            isLoadingRadar = false

            let latestScan = observed.last?.timestamp ?? .distantPast
            let forecast = await forecastTask.value.filter { $0.timestamp > latestScan }

            guard !forecast.isEmpty,
                  WeatherRequestLocationKey(store.screenState.location)
                    == WeatherRequestLocationKey(location) else { return }

            let wasPlaying = playback.isPlaying
            let selectedID = playback.selectedFrame?.id
            playback.replaceFrames(observed + forecast)
            if let selectedID, let index = playback.frames.firstIndex(where: { $0.id == selectedID }) {
                playback.select(index: index)
            }
            playback.isPlaying = wasPlaying
        } catch {
            forecastTask.cancel()
            radarError = error.localizedDescription
            isLoadingRadar = false
        }
    }
}

/// Thin subview isolating `RadarMapView` so 600ms frame ticks only update the map overlay
/// without re-evaluating `RadarView`'s `GeometryReader` or `RadarHeader`.
private struct RadarMapLayer: View {
    let location: WeatherLocation
    let playback: RadarPlaybackState
    let recenterToken: Int
    let isActive: Bool
    let legalInsets: UIEdgeInsets

    var body: some View {
        RadarMapView(
            location: location,
            frames: playback.frames,
            selectedFrameID: playback.selectedFrame?.id,
            recenterToken: recenterToken,
            isActive: isActive,
            legalInsets: legalInsets,
            onPrefetchUpdate: { update in
                playback.prefetchProgress = update.progress
                playback.readyFrameIDs = update.readyFrameIDs
            }
        )
    }
}

private struct HeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private extension View {
    func onHeightChange(_ action: @escaping (CGFloat) -> Void) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: HeightPreferenceKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(HeightPreferenceKey.self, perform: action)
    }
}

private struct RadarHeader: View {
    let location: WeatherLocation
    let isLoading: Bool
    let recenterFeedback: Int
    let onRecenter: () -> Void
    let onRefresh: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            LocationMenu {
                HStack(spacing: 10) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(WeatherTheme.prominentButtonFill.gradient, in: Circle())

                    VStack(alignment: .leading, spacing: 0) {
                        Text("RADAR")
                            .font(.caption2.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(WeatherTheme.secondaryText)

                        HStack(spacing: 5) {
                            Text(location.name)
                                .font(.headline)
                                .foregroundStyle(WeatherTheme.primaryText)
                                .lineLimit(1)

                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(WeatherTheme.secondaryText)
                        }
                    }
                }
                .padding(.leading, 6)
                .padding(.trailing, 16)
                .padding(.vertical, 6)
                .radarGlass(in: Capsule())
            }
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            VStack(spacing: 0) {
                mapButton(action: onRefresh, label: "Refresh radar") {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .tint(WeatherTheme.accent)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(isLoading)

                Divider()
                    .frame(width: 24)

                mapButton(action: onRecenter, label: "Recenter radar map") {
                    Image(systemName: "location.fill")
                }
                .sensoryFeedback(.selection, trigger: recenterFeedback)
            }
            .radarGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    private func mapButton<Content: View>(
        action: @escaping () -> Void,
        label: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Button(action: action) {
            content()
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(WeatherTheme.accent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct RadarGlassModifier<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    let shape: S

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else if reduceTransparency || contrast == .increased {
            content.background {
                shape
                    .fill(Color(uiColor: .secondarySystemBackground))
                    .overlay(shape.stroke(WeatherTheme.primaryText.opacity(0.22), lineWidth: 1))
                    .shadow(color: WeatherTheme.shadow, radius: 12, y: 4)
            }
        } else {
            content.background {
                shape
                    .fill(.regularMaterial)
                    .overlay(shape.stroke(WeatherTheme.cardStroke, lineWidth: 1))
                    .shadow(color: WeatherTheme.shadow, radius: 12, y: 4)
            }
        }
    }
}

extension View {
    /// Floating map chrome: Liquid Glass where available, frosted material otherwise.
    func radarGlass<S: Shape>(in shape: S) -> some View {
        modifier(RadarGlassModifier(shape: shape))
    }
}

private struct RadarStatusCard: View {
    let icon: String?
    let title: String
    let message: String
    var retryAction: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Group {
                    if let icon {
                        Image(systemName: icon)
                            .font(.title3)
                            .foregroundStyle(WeatherTheme.accent)
                            .accessibilityHidden(true)
                    } else {
                        ProgressView()
                            .tint(WeatherTheme.accent)
                    }
                }
                .frame(width: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WeatherTheme.primaryText)

                    Text(message)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 0)

            if let retryAction {
                Button("Retry", action: retryAction)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(WeatherTheme.prominentButtonFill, in: Capsule())
                    .buttonStyle(.plain)
            }
        }
        .padding(14)
        .radarGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
