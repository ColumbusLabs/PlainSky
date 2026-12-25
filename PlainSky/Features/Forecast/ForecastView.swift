import SwiftUI

struct ForecastView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .largeTitle) private var headerTempSize: CGFloat = 40

    /// Viewport and chrome heights measured via `onGeometryChange` so the daily
    /// list fills the remaining screen height without nested `GeometryReader`s.
    @State private var viewportHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0

    private let topPadding: CGFloat = 4
    private let bottomPadding: CGFloat = 24
    private let topID = "forecast-top"

    /// Whether the selected mode is showing its forecast rather than a loading
    /// or unavailable card.
    private var showsForecastData: Bool {
        switch router.forecastMode {
        case .daily: store.daily.value != nil
        case .hourly: store.hourly.value != nil
        }
    }

    private var availableDailyHeight: CGFloat {
        guard viewportHeight > 0, chromeHeight > 0 else { return 0 }
        return max(
            0,
            viewportHeight - topPadding - bottomPadding - chromeHeight - WeatherTheme.sectionSpacing
        )
    }

    private var mode: Binding<ForecastMode> {
        Binding(
            get: { router.forecastMode },
            set: { router.forecastMode = $0 }
        )
    }

    var body: some View {
        ZStack {
            WeatherBackdrop(style: .current(for: store))

            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: WeatherTheme.sectionSpacing) {
                        VStack(spacing: WeatherTheme.sectionSpacing) {
                            header
                                .padding(.bottom, 10)

                            if let source = store.current.validation?.source,
                               source.provider == .weatherKit,
                               source.attributionLegalURL != nil {
                                WeatherCard {
                                    WeatherProviderAttributionView(metadata: source)
                                }
                            }

                            ForecastModePicker(selection: mode)

                            RefreshErrorBanner()
                        }
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { height in
                            if abs(height - chromeHeight) > 0.5 {
                                chromeHeight = height
                            }
                        }

                        forecastContent(availableHeight: availableDailyHeight)
                    }
                    .padding(.horizontal, WeatherTheme.horizontalPadding)
                    .padding(.top, topPadding)
                    .padding(.bottom, bottomPadding)
                    .id(topID)
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    if abs(height - viewportHeight) > 0.5 {
                        viewportHeight = height
                    }
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    await store.refresh()
                }
                // The content can collapse to a single card while scrolled far down:
                // a refresh swaps the hourly list for a loading card, or "See all"
                // on Today switches to the shorter daily list. The scroll view keeps
                // the old offset and shows only the backdrop, so return to the top.
                .onChange(of: showsForecastData) { _, showsData in
                    if !showsData {
                        scroller.scrollTo(topID, anchor: .top)
                    }
                }
                .onChange(of: router.forecastMode) { _, _ in
                    scroller.scrollTo(topID, anchor: .top)
                }
            }
        }
        .navigationTitle("Forecast")
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private func forecastContent(availableHeight: CGFloat) -> some View {
        switch router.forecastMode {
        case .daily:
            if let daily = store.daily.value {
                DailyForecastList(items: daily, minimumHeight: availableHeight)
            } else if store.daily.isLoading {
                WeatherLoadingCard(title: "Loading daily forecast")
            } else {
                WeatherUnavailableCard(
                    title: "Daily forecast unavailable",
                    message: store.daily.message
                        ?? "No daily forecast data was returned."
                )
            }

        case .hourly:
            if let hourly = store.hourly.value {
                HourlyForecastView(items: hourly)
            } else if store.hourly.isLoading {
                WeatherLoadingCard(title: "Loading hourly forecast")
            } else {
                WeatherUnavailableCard(
                    title: "Hourly forecast unavailable",
                    message: store.hourly.message
                        ?? "No hourly forecast data was returned."
                )
            }
        }
    }

    private var header: some View {
        let current = store.current.value

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    headerTitleColumn
                    headerCurrentSummary(current, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .bottom, spacing: 12) {
                    headerTitleColumn
                    Spacer(minLength: 8)
                    headerCurrentSummary(current, alignment: .trailing)
                }
            }
        }
        .foregroundStyle(WeatherTheme.heroText)
        .heroTextShadow()
        .padding(.top, 8)
    }

    private var headerTitleColumn: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text("Forecast")
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)

                if store.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(WeatherTheme.heroText)
                        .accessibilityLabel("Refreshing forecast")
                }
            }

            LocationMenu {
                HStack(spacing: 6) {
                    Text(store.location.displayName)
                        .font(.body.weight(.medium))
                        .lineLimit(1)

                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(WeatherTheme.heroText)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
        }
    }

    private func headerCurrentSummary(
        _ current: CurrentConditions?,
        alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            if let current {
                HStack(spacing: 8) {
                    ConditionIcon(
                        condition: current.condition,
                        isDaytime: WeatherDaylight.isDaytime(
                            Date(),
                            solar: store.solarEvents.value
                        ),
                        size: 30
                    )

                    Text(WeatherFormatters.temperature(
                        current.temperature,
                        unitSystem: store.unitSystem
                    ))
                    .font(.system(size: headerTempSize, weight: .semibold))
                    .monospacedDigit()
                }

                Text(current.conditionDescription)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            } else {
                Text("—")
                    .font(.system(size: headerTempSize, weight: .semibold))
                    .monospacedDigit()
                    .accessibilityHidden(true)
                Text(store.current.isLoading
                    ? "Checking conditions"
                    : "Current conditions unavailable")
                    .font(.caption)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ForecastModePicker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var selection: ForecastMode
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ForecastMode.allCases) { mode in
                let isSelected = selection == mode

                Button {
                    if reduceMotion {
                        selection = mode
                    } else {
                        withAnimation(.snappy(duration: 0.25)) {
                            selection = mode
                        }
                    }
                } label: {
                    Text(mode.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? WeatherTheme.primaryText : WeatherTheme.secondaryText)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background {
                            if isSelected {
                                let pill = RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(WeatherTheme.selectedSegmentFill)
                                    .shadow(color: WeatherTheme.shadow, radius: 4, y: 1)

                                if reduceMotion {
                                    pill
                                } else {
                                    pill.matchedGeometryEffect(id: "selection", in: namespace)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .weatherSurface(cornerRadius: 15)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Forecast view")
    }
}
