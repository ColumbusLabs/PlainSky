import SwiftUI
import WidgetKit

@main
struct PlainSkyWidgetBundle: WidgetBundle {
    var body: some Widget {
        ConditionsWidget()
    }
}

struct ConditionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PlainSkyShared.conditionsWidgetKind, provider: ConditionsProvider()) { entry in
            ConditionsWidgetView(entry: entry)
                .containerBackground(for: .widget) { ConditionsWidgetView.background }
        }
        .configurationDisplayName("Conditions")
        .description("Current temperature, today's high and low, and the next three hours.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

struct ConditionsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetWeatherSnapshot?
    let unitSystem: WeatherUnitSystem
}

struct ConditionsProvider: TimelineProvider {
    /// Cached data younger than this is shown without contacting NWS.
    private static let reuseAge: TimeInterval = 15 * 60

    func placeholder(in context: Context) -> ConditionsEntry {
        ConditionsEntry(date: Date(), snapshot: .sample, unitSystem: .us)
    }

    func getSnapshot(in context: Context, completion: @escaping (ConditionsEntry) -> Void) {
        let settings = SharedWeatherSettings()
        let cached = Self.loadCachedSnapshot(settings: settings)
        completion(ConditionsEntry(
            date: Date(),
            snapshot: cached ?? (context.isPreview ? .sample : nil),
            unitSystem: settings.unitSystem
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ConditionsEntry>) -> Void) {
        Task { @MainActor in
            let settings = SharedWeatherSettings()
            let snapshot = await Self.loadSnapshot(settings: settings)
            let now = Date()

            // One entry per hour boundary so the three hourly columns advance
            // even between data refreshes.
            var dates = [now]
            if let nextHour = Calendar.current.nextDate(
                after: now,
                matching: DateComponents(minute: 0),
                matchingPolicy: .nextTime
            ) {
                dates += (0..<4).map { nextHour.addingTimeInterval(Double($0) * 3600) }
            }

            if let snapshot {
                dates += [snapshot.currentStamp, snapshot.hourlyStamp, snapshot.highStamp, snapshot.lowStamp]
                    .compactMap { $0?.expiresAt }
                    .filter { $0 > now && $0 <= now.addingTimeInterval(4 * 60 * 60) }
            }
            dates = Array(Set(dates)).sorted()
            let entries = dates.map {
                ConditionsEntry(date: $0, snapshot: snapshot?.displayable(at: $0), unitSystem: settings.unitSystem)
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
        }
    }

    @MainActor
    private static func loadSnapshot(settings: SharedWeatherSettings) async -> WidgetWeatherSnapshot? {
        guard let place = settings.homePlace else { return nil }
        let now = Date()
        let placeKey = WeatherRequestLocationKey(place)
        let appSnapshot = settings.widgetSnapshot.flatMap {
            WeatherRequestLocationKey($0.location) == placeKey ? $0 : nil
        }
        let extensionSnapshot = settings.widgetExtensionSnapshot.flatMap {
            WeatherRequestLocationKey($0.location) == placeKey ? $0 : nil
        }
        let cached = WidgetWeatherSnapshot.combining(
            [appSnapshot, extensionSnapshot],
            for: place,
            at: now
        )
        if let cached, cached.temperature != nil, !cached.hours.isEmpty,
           cached.high != nil || cached.low != nil,
           now.timeIntervalSince(cached.asOf) < reuseAge {
            return cached
        }

        let state = await WidgetWeatherFetcher.live.fetch(for: place)
        let finishedAt = Date()

        // A place can change while the provider is suspended.
        guard let currentPlace = settings.homePlace,
              WeatherRequestLocationKey(currentPlace) == placeKey else {
            return loadCachedSnapshot(settings: settings, at: finishedAt)
        }

        if let fresh = WidgetWeatherSnapshot(state: state, asOf: finishedAt) {
            let updatedExtension = extensionSnapshot?.merging(fresh, at: finishedAt) ?? fresh
            settings.widgetExtensionSnapshot = updatedExtension
            return WidgetWeatherSnapshot.combining(
                [appSnapshot, updatedExtension],
                for: place,
                at: finishedAt
            )
        }

        return cached?.displayable(at: finishedAt)
    }

    private static func loadCachedSnapshot(
        settings: SharedWeatherSettings,
        at date: Date = Date()
    ) -> WidgetWeatherSnapshot? {
        settings.displayableWidgetSnapshot(at: date)
    }
}

private extension URLSession {
    /// Sized for WidgetKit's 30 MB memory limit instead of reusing the main
    /// app's 16 MB / 64 MB `URLSession.weather` cache.
    static let widget: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(
            memoryCapacity: 1 * 1024 * 1024,
            diskCapacity: 4 * 1024 * 1024
        )
        configuration.requestCachePolicy = .useProtocolCachePolicy
        configuration.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: configuration)
    }()
}

/// Lightweight NWS fetch pipeline for the widget extension: fetches only
/// `/points` (via local metadata cache), nearest station observation, base
/// `/forecast/hourly`, and `/forecast` daily, skipping `/alerts/active` and
/// `/gridpoints` enrichment entirely to stay well under WidgetKit's memory cap.
private struct WidgetWeatherFetcher: Sendable {
    static let live = WidgetWeatherFetcher()

    private static let maximumStationCount = 5
    private static let overallTimeout: Duration = .seconds(20)

    private let client: NWSAPIClient
    private let metadataCache: NWSLocationMetadataCache
    private let now: @Sendable () -> Date

    init(
        client: NWSAPIClient = NWSAPIClient(httpClient: URLSessionHTTPClient(session: .widget)),
        metadataCache: NWSLocationMetadataCache = NWSLocationMetadataCache(fileURL: Self.metadataFileURL),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.client = client
        self.metadataCache = metadataCache
        self.now = now
    }

    func fetch(for location: WeatherLocation) async -> WeatherScreenState {
        let context = WeatherRefreshContext(location: location, trigger: .automatic)
        let collector = await WidgetWeatherRefreshCollector(location: location)

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await fetchProducts(for: location, context: context, collector: collector)
            }
            group.addTask {
                try? await Task.sleep(for: Self.overallTimeout)
            }
            await group.next()
            group.cancelAll()
        }

        return await collector.state
    }

    private func fetchProducts(
        for location: WeatherLocation,
        context: WeatherRefreshContext,
        collector: WidgetWeatherRefreshCollector
    ) async {
        let routingContext = context.requestContext(for: .routingMetadata)
        guard let initialRoute = try? await metadataCache.point(for: location, load: {
            try await client.pointMetadata(for: location, context: routingContext)
        }) else {
            return
        }

        let initialRevision = Self.routeRevision(for: initialRoute)
        await collector.receive(WeatherProductUpdate(
            identity: context.identity,
            sourceRevision: initialRevision,
            event: .routeRevision(initialRevision, timeZoneIdentifier: initialRoute.timeZone)
        ))

        let dailyContext = context.requestContext(for: .dailyForecast)
        let hourlyContext = context.requestContext(for: .hourlyForecast)

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                let (state, revision) = await fetchCurrent(
                    for: location,
                    initialRoute: initialRoute,
                    context: context,
                    routingContext: routingContext
                )
                await collector.receive(WeatherProductUpdate(
                    identity: context.identity,
                    sourceRevision: revision,
                    event: .current(state)
                ))
            }

            group.addTask {
                let outcome = await fetchWithRouteRecovery(
                    for: location,
                    initialRoute: initialRoute,
                    routingContext: routingContext
                ) { route in
                    try await client.hourlyForecast(url: route.forecastHourly, context: hourlyContext)
                }
                let route = outcome.route
                let revision = Self.routeRevision(for: route)
                if revision != initialRevision {
                    await collector.receive(WeatherProductUpdate(
                        identity: context.identity,
                        sourceRevision: revision,
                        event: .routeRevision(revision, timeZoneIdentifier: route.timeZone)
                    ))
                }
                let state: WeatherProductState<[HourlyForecastItem]>
                if let response = outcome.value {
                    let validatedAt = now()
                    let items = NWSMapper.hourlyForecast(
                        response: response,
                        grid: nil,
                        sourceName: "NWS \(route.gridId) forecast grid",
                        fetchedAt: validatedAt
                    )
                    if let source = items.first?.source {
                        state = .available(
                            items,
                            WeatherValidationMetadata(
                                source: source,
                                validatedAt: validatedAt,
                                sourceRevision: revision
                            )
                        )
                    } else {
                        state = .unavailable("NWS returned no usable hourly forecast periods.")
                    }
                } else {
                    state = .unavailable("Unable to refresh the NWS hourly forecast.")
                }
                await collector.receive(WeatherProductUpdate(
                    identity: context.identity,
                    sourceRevision: revision,
                    event: .hourly(state)
                ))
            }

            group.addTask {
                let outcome = await fetchWithRouteRecovery(
                    for: location,
                    initialRoute: initialRoute,
                    routingContext: routingContext
                ) { route in
                    try await client.forecast(url: route.forecast, context: dailyContext)
                }
                let route = outcome.route
                let revision = Self.routeRevision(for: route)
                if revision != initialRevision {
                    await collector.receive(WeatherProductUpdate(
                        identity: context.identity,
                        sourceRevision: revision,
                        event: .routeRevision(revision, timeZoneIdentifier: route.timeZone)
                    ))
                }
                let state: WeatherProductState<[DailyForecastItem]>
                if let response = outcome.value {
                    let validatedAt = now()
                    let items = NWSMapper.dailyForecast(
                        response: response,
                        timeZoneIdentifier: route.timeZone,
                        sourceName: "NWS \(route.gridId) forecast grid",
                        fetchedAt: validatedAt
                    )
                    if let source = items.first?.source {
                        state = .available(
                            items,
                            WeatherValidationMetadata(
                                source: source,
                                validatedAt: validatedAt,
                                sourceRevision: revision
                            )
                        )
                    } else {
                        state = .unavailable("NWS returned no usable daily forecast periods.")
                    }
                } else {
                    state = .unavailable("Unable to refresh the NWS daily forecast.")
                }
                await collector.receive(WeatherProductUpdate(
                    identity: context.identity,
                    sourceRevision: revision,
                    event: .daily(state)
                ))
            }
        }
    }

    private func fetchCurrent(
        for location: WeatherLocation,
        initialRoute: NWSPointProperties,
        context: WeatherRefreshContext,
        routingContext: HTTPRequestContext
    ) async -> (WeatherProductState<CurrentConditions>, String) {
        let directoryContext = context.requestContext(for: .stationDirectory)
        let directoryOutcome = await fetchWithRouteRecovery(
            for: location,
            initialRoute: initialRoute,
            routingContext: routingContext
        ) { route in
            let revision = Self.routeRevision(for: route)
            return try await metadataCache.stationDirectory(
                for: location,
                routeRevision: revision
            ) {
                try await client.stationDirectoryMetadata(
                    url: route.observationStations,
                    context: directoryContext
                )
            }
        }

        let revision = Self.routeRevision(for: directoryOutcome.route)
        guard let stations = directoryOutcome.value?.prefix(Self.maximumStationCount),
              !stations.isEmpty else {
            return (.unavailable("No fresh usable NWS station observation was available."), revision)
        }

        let clock = ContinuousClock()
        let overallDeadline = context.monotonicStart.advanced(by: context.requestBudgets.current)

        for station in stations {
            if Task.isCancelled || clock.now >= overallDeadline { break }
            let candidateDeadline = min(
                overallDeadline,
                clock.now.advanced(by: context.requestBudgets.currentCandidate)
            )
            let candidateContext = HTTPRequestContext(
                product: .currentConditions,
                identity: context.identity,
                deadline: candidateDeadline,
                retryPolicy: .none
            )
            guard let observation = try? await client.latestObservation(
                stationIdentifier: station.stationIdentifier,
                context: candidateContext
            ) else {
                continue
            }
            let validatedAt = now()
            if var current = NWSMapper.currentConditions(
                station: station,
                observation: observation,
                fetchedAt: validatedAt,
                now: validatedAt
            ) {
                current.source.validatedAt = validatedAt
                return (
                    .available(
                        current,
                        WeatherValidationMetadata(
                            source: current.source,
                            validatedAt: validatedAt,
                            sourceRevision: revision
                        )
                    ),
                    revision
                )
            }
        }

        return (.unavailable("No fresh usable NWS station observation was available."), revision)
    }

    private func fetchWithRouteRecovery<Value: Sendable>(
        for location: WeatherLocation,
        initialRoute: NWSPointProperties,
        routingContext: HTTPRequestContext,
        operation: @Sendable (NWSPointProperties) async throws -> Value
    ) async -> (value: Value?, route: NWSPointProperties) {
        do {
            return (try await operation(initialRoute), initialRoute)
        } catch {
            guard Self.isInvalidRouteResponse(error) else {
                return (nil, initialRoute)
            }
        }

        await metadataCache.invalidate(location)
        guard let refreshedRoute = try? await metadataCache.point(for: location, load: {
            try await client.pointMetadata(for: location, context: routingContext)
        }) else {
            return (nil, initialRoute)
        }

        let value = try? await operation(refreshedRoute)
        return (value, refreshedRoute)
    }

    private static func isInvalidRouteResponse(_ error: Error) -> Bool {
        guard case let ProviderError.httpStatus(statusCode) = error else { return false }
        return statusCode == 404 || statusCode == 410
    }

    private static func routeRevision(for point: NWSPointProperties) -> String {
        "\(point.gridId):\(point.gridX):\(point.gridY)"
    }

    private static var metadataFileURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("PlainSkyWidget/NWSLocationMetadata-v1.json", isDirectory: false)
    }
}

struct ConditionsWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: ConditionsEntry

    static let background = LinearGradient(
        stops: [
            .init(color: Color(red: 0 / 255, green: 88 / 255, blue: 122 / 255), location: 0),
            .init(color: Color(red: 0 / 255, green: 102 / 255, blue: 136 / 255), location: 0.55),
            .init(color: Color(red: 18 / 255, green: 114 / 255, blue: 145 / 255), location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    var body: some View {
        if let snapshot = entry.snapshot {
            content(snapshot)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("PlainSky")
                    .font(.system(size: 15, weight: .semibold))
                    .widgetAccentable()
                Text("Weather unavailable. Open the app to refresh.")
                    .font(.system(size: 13, weight: .regular))
                    .opacity(0.92)
                Spacer()
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("PlainSky. Weather unavailable. Open the app to refresh.")
        }
    }

    private func content(_ snapshot: WidgetWeatherSnapshot) -> some View {
        let hours = snapshot.upcomingHours(after: entry.date)
        let isDaytime = WeatherDaylight.isDaytime(entry.date, solar: snapshot.solar)

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.location.name)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)

                heroRow(snapshot, isDaytime: isDaytime)

                Text(highLowLine(snapshot))
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .opacity(0.92)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 14)

            Spacer(minLength: 6)

            HStack(spacing: 0) {
                if hours.isEmpty {
                    Text("Hourly forecast unavailable")
                        .font(.system(size: 12, weight: .regular))
                        .opacity(0.92)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                }
                ForEach(hours, id: \.date) { hour in
                    VStack(spacing: 3) {
                        Text(Self.compactHour(hour.date))
                            .font(.system(size: 12, weight: .regular))
                            .monospacedDigit()
                            .opacity(0.9)
                        Text(temperature(hour.temperature))
                            .font(.system(size: 16, weight: .semibold))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, hours.isEmpty ? 0 : 6)

            Spacer(minLength: 6)

            Text("Checked \(Self.compactTime(snapshot.asOf))")
                .font(.system(size: 11, weight: .regular))
                .monospacedDigit()
                .opacity(0.9)
                .lineLimit(1)
                .padding(.horizontal, 14)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary(for: snapshot, hours: hours, isDaytime: isDaytime))
    }

    @ViewBuilder
    private func heroRow(_ snapshot: WidgetWeatherSnapshot, isDaytime: Bool) -> some View {
        if let temp = snapshot.temperature {
            HStack(alignment: .center, spacing: 5) {
                Text(temperature(temp))
                    .font(.system(size: 25, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .layoutPriority(2)
                    .widgetAccentable()

                if let condition = snapshot.condition {
                    Image(systemName: condition.symbolName(isDaytime: isDaytime))
                        .symbolRenderingMode(renderingMode == .fullColor ? .multicolor : .hierarchical)
                        .font(.system(size: 16, weight: .medium))
                        .layoutPriority(1)
                        .widgetAccentable()
                }

                if let description = snapshot.conditionDescription, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 12, weight: .medium))
                        .opacity(0.92)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        } else {
            Text(currentLine(snapshot))
                .font(.system(size: 16, weight: .medium))
                .opacity(0.92)
                .lineLimit(1)
        }
    }

    private func currentLine(_ snapshot: WidgetWeatherSnapshot) -> String {
        guard let temp = snapshot.temperature else { return "Unavailable" }
        let formatted = temperature(temp)
        guard let description = snapshot.conditionDescription, !description.isEmpty else { return formatted }
        return "\(formatted) \(description)"
    }

    private func highLowLine(_ snapshot: WidgetWeatherSnapshot) -> String {
        switch (snapshot.high, snapshot.low) {
        case let (high?, low?): "H \(temperature(high)) • L \(temperature(low))"
        case let (high?, nil): "H \(temperature(high))"
        case let (nil, low?): "L \(temperature(low))"
        case (nil, nil): "High/low unavailable"
        }
    }

    private func accessibilitySummary(
        for snapshot: WidgetWeatherSnapshot,
        hours: [WidgetWeatherSnapshot.Hour],
        isDaytime: Bool
    ) -> String {
        var parts: [String] = [snapshot.location.name]

        if let temp = snapshot.temperature {
            let conditionText = snapshot.conditionDescription
                ?? snapshot.condition?.displayName(isDaytime: isDaytime)
            if let conditionText, !conditionText.isEmpty {
                parts.append("Currently \(temperature(temp)), \(conditionText)")
            } else {
                parts.append("Currently \(temperature(temp))")
            }
        } else {
            parts.append("Current conditions unavailable")
        }

        switch (snapshot.high, snapshot.low) {
        case let (high?, low?):
            parts.append("High \(temperature(high)), low \(temperature(low))")
        case let (high?, nil):
            parts.append("High \(temperature(high))")
        case let (nil, low?):
            parts.append("Low \(temperature(low))")
        case (nil, nil):
            parts.append("High and low unavailable")
        }

        if hours.isEmpty {
            parts.append("Hourly forecast unavailable")
        } else {
            let hourlyText = hours
                .map { "\(WeatherFormatters.hourLabel($0.date)) \(temperature($0.temperature))" }
                .joined(separator: ", ")
            parts.append("Next hours: \(hourlyText)")
        }

        parts.append("Checked \(WeatherFormatters.hour(snapshot.asOf))")
        return parts.joined(separator: ". ")
    }

    private func temperature(_ fahrenheit: Double) -> String {
        WeatherFormatters.temperature(fahrenheit, unitSystem: entry.unitSystem)
    }

    /// "1p", "12a"
    static func compactHour(_ date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        return "\(hour % 12 == 0 ? 12 : hour % 12)\(hour < 12 ? "a" : "p")"
    }

    /// "12:30p"
    static func compactTime(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        return "\(hour % 12 == 0 ? 12 : hour % 12):\(String(format: "%02d", minute))\(hour < 12 ? "a" : "p")"
    }
}

private extension WidgetWeatherSnapshot {
    static var sample: WidgetWeatherSnapshot {
        let now = Date()
        let start = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        return WidgetWeatherSnapshot(
            location: WeatherLocation(name: "Franklin", region: "", latitude: 35.92, longitude: -86.87),
            temperature: 69,
            conditionDescription: "Sunny",
            condition: .clear,
            high: 75,
            low: 44,
            hours: (1...3).map { .init(date: start.addingTimeInterval(Double($0) * 3600), temperature: 69 + Double($0)) },
            currentProvider: .mock,
            asOf: now
        )
    }
}

#Preview(as: .systemSmall) {
    ConditionsWidget()
} timeline: {
    ConditionsEntry(date: Date(), snapshot: .sample, unitSystem: .us)
}
