import Observation
import SwiftUI

@MainActor
@Observable
final class WeatherStore {
    @ObservationIgnored var snapshot: WeatherSnapshot

    // Granular tracked product storage so updating one product (e.g. alerts or
    // UV index) does not invalidate views observing unrelated products.
    private(set) var location: WeatherLocation
    private(set) var refreshIdentity: WeatherRefreshIdentity?
    private(set) var routeRevision: String?
    private(set) var timeZoneIdentifier: String?
    private(set) var current: WeatherProductState<CurrentConditions>
    private(set) var hourly: WeatherProductState<[HourlyForecastItem]>
    private(set) var daily: WeatherProductState<[DailyForecastItem]>
    private(set) var alerts: WeatherProductState<[WeatherAlert]>
    private(set) var minutePrecipitation: WeatherProductState<[MinutePrecipitationSample]>
    private(set) var uvIndex: WeatherProductState<Int>
    private(set) var solarEvents: WeatherProductState<SolarWeather>
    private(set) var radar: WeatherProductState<Void>

    var screenState: WeatherScreenState {
        get {
            WeatherScreenState(
                location: location,
                identity: refreshIdentity,
                routeRevision: routeRevision,
                timeZoneIdentifier: timeZoneIdentifier,
                current: current,
                hourly: hourly,
                daily: daily,
                alerts: alerts,
                minutePrecipitation: minutePrecipitation,
                uvIndex: uvIndex,
                solarEvents: solarEvents,
                radar: radar
            )
        }
        set {
            applyScreenState(newValue)
        }
    }

    var savedLocations: [WeatherLocation]
    var isRefreshing = false
    private(set) var isRefreshInFlight = false
    var isScreenMasked = false
    /// True while a cold start or resume has no current conditions yet. The
    /// app holds a loading screen instead of showing a background that may not
    /// match the weather, until `isReadyToReveal` or the caller's time limit.
    private(set) var isHoldingReveal = false
    var lastRefreshError: String?
    var isShowingPlaceholderData: Bool

    var unitSystem: WeatherUnitSystem {
        didSet {
            guard unitSystem != oldValue else { return }
            preferences.saveUnitSystem(unitSystem)
        }
    }

    var appearance: AppearanceMode {
        didSet {
            guard appearance != oldValue else { return }
            preferences.saveAppearance(appearance)
        }
    }

    private let repository: any WeatherRepository
    private let preferences: WeatherPreferences
    private let usesFreshOnlyState: Bool
    private let freshnessPolicy: WeatherFreshnessPolicy
    private var loadGeneration = 0
    private var activeLoad: Task<Void, Never>?
    private var inactiveAt: Date?
    private var pendingSolarEvents: WeatherProductState<SolarWeather>?
    private var didMarkFirstFreshSection = false
    private var didMarkFreshCurrent = false
    private var didMarkCoreCompletion = false

    init(
        repository: (any WeatherRepository)? = nil,
        snapshot: WeatherSnapshot = MockWeather.snapshot,
        savedLocations: [WeatherLocation]? = nil,
        preferences: WeatherPreferences? = nil,
        isShowingPlaceholderData: Bool = false,
        initialScreenState: WeatherScreenState? = nil,
        usesFreshOnlyState: Bool = false,
        freshnessPolicy: WeatherFreshnessPolicy = WeatherFreshnessPolicy()
    ) {
        let resolvedPreferences = preferences ?? .live

        self.repository = repository ?? PreviewWeatherRepository()
        self.preferences = resolvedPreferences
        self.isShowingPlaceholderData = isShowingPlaceholderData
        self.usesFreshOnlyState = usesFreshOnlyState
        self.freshnessPolicy = freshnessPolicy
        self.unitSystem = resolvedPreferences.loadUnitSystem() ?? .us
        self.appearance = resolvedPreferences.loadAppearance() ?? .system
        self.savedLocations = savedLocations
            ?? resolvedPreferences.loadSavedLocations()
            ?? MockWeather.savedLocations

        var initialSnapshot = snapshot
        if let lastLocation = resolvedPreferences.loadLastLocation() {
            initialSnapshot.location = lastLocation
        }
        self.snapshot = initialSnapshot
        let resolvedScreenState = initialScreenState ?? WeatherScreenState(preview: initialSnapshot)
        self.location = resolvedScreenState.location
        self.refreshIdentity = resolvedScreenState.identity
        self.routeRevision = resolvedScreenState.routeRevision
        self.timeZoneIdentifier = resolvedScreenState.timeZoneIdentifier
        self.current = resolvedScreenState.current
        self.hourly = resolvedScreenState.hourly
        self.daily = resolvedScreenState.daily
        self.alerts = resolvedScreenState.alerts
        self.minutePrecipitation = resolvedScreenState.minutePrecipitation
        self.uvIndex = resolvedScreenState.uvIndex
        self.solarEvents = resolvedScreenState.solarEvents
        self.radar = resolvedScreenState.radar
        isHoldingReveal = usesFreshOnlyState && !isReadyToReveal
    }

    /// The products that decide the background and the top of the Today
    /// screen have each resolved, whether with a value or an error.
    var isReadyToReveal: Bool {
        !current.isLoading
            && !hourly.isLoading
            && !daily.isLoading
            && !solarEvents.isLoading
    }

    func releaseReveal() {
        if isHoldingReveal {
            isHoldingReveal = false
        }
    }

    func refreshIfNeeded(
        maxAge: TimeInterval = 10 * 60,
        trigger: WeatherRefreshTrigger = .automatic
    ) async {
        guard !isRefreshInFlight else { return }

        if usesFreshOnlyState {
            let now = freshnessPolicy.now()
            let coreIsFresh = freshnessPolicy.isFresh(
                current.validation ?? .unvalidated,
                for: .currentConditions,
                now: now
            ) && freshnessPolicy.isFresh(
                hourly.validation ?? .unvalidated,
                for: .hourlyForecast,
                now: now
            ) && freshnessPolicy.isFresh(
                daily.validation ?? .unvalidated,
                for: .dailyForecast,
                now: now
            ) && freshnessPolicy.isFresh(
                alerts.validation ?? .unvalidated,
                for: .alerts,
                now: now
            )

            guard !coreIsFresh else { return }
            await refresh(trigger: trigger)
            return
        }

        let age = Date().timeIntervalSince(snapshot.fetchedAt)
        let hasPendingProducts = snapshot.availability.values
            .contains { $0.isLoading }

        guard age >= maxAge || hasPendingProducts else { return }

        await refresh(trigger: trigger)
    }

    func refresh(trigger: WeatherRefreshTrigger = .manual) async {
        loadGeneration += 1
        let generation = loadGeneration
        let requestedLocation = location

        activeLoad?.cancel()

        let context = WeatherRefreshContext(
            location: requestedLocation,
            now: freshnessPolicy.now(),
            trigger: trigger
        )
        didMarkFirstFreshSection = false
        didMarkFreshCurrent = false
        didMarkCoreCompletion = false
        pendingSolarEvents = nil
        switch trigger {
        case .startup:
            WeatherInstrumentation.mark("Weather refresh startup")
        case .foreground:
            WeatherInstrumentation.mark("Weather refresh foreground resume")
        case .manual:
            WeatherInstrumentation.mark("Weather refresh manual")
        case .locationChange:
            WeatherInstrumentation.mark("Weather refresh location change")
        case .automatic:
            WeatherInstrumentation.mark("Weather refresh automatic")
        }
        if !isRefreshInFlight {
            isRefreshInFlight = true
        }
        let previous = screenState
        var next = previous
        next.beginRefresh(context)
        if usesFreshOnlyState,
           WeatherRequestLocationKey(previous.location) == context.identity.locationKey {
            retainReusableProducts(from: previous, into: &next, now: context.startedAt)
        }
        applyScreenState(next)

        let load = Task {
            await performRefresh(
                generation: generation,
                location: requestedLocation,
                context: context
            )
        }
        activeLoad = load
        await load.value
        if generation == loadGeneration {
            activeLoad = nil
        }
    }

    private func performRefresh(
        generation: Int,
        location requestedLocation: WeatherLocation,
        context: WeatherRefreshContext
    ) async {
        guard generation == loadGeneration else { return }

        if !isRefreshing {
            isRefreshing = true
        }
        if lastRefreshError != nil {
            lastRefreshError = nil
        }

        do {
            try await repository.updates(
                for: requestedLocation,
                context: context
            ) { update in
                guard generation == self.loadGeneration else { return }
                self.apply(update)
            }

            try Task.checkCancellation()
        } catch {
            guard generation == loadGeneration else { return }
            lastRefreshError = error.localizedDescription
            resolvePendingProducts(with: error.localizedDescription)
        }

        if generation == loadGeneration {
            if isRefreshing { isRefreshing = false }
            if isRefreshInFlight { isRefreshInFlight = false }
            activeLoad = nil
            // Nothing more is coming from this load, so hold no longer.
            releaseReveal()
        }
    }

    /// Returns whether `candidate` represents the currently active location in
    /// saved-place pickers. Matches by stable ID, and treats any two
    /// current-location entries as the same active slot even if their
    /// coordinates or IDs drifted across launches.
    func isSelectedLocation(_ candidate: WeatherLocation) -> Bool {
        if candidate.id == location.id {
            return true
        }
        if candidate.isCurrentLocation && location.isCurrentLocation {
            return true
        }
        return false
    }

    func select(_ location: WeatherLocation) {
        let changedLocation = WeatherRequestLocationKey(self.location)
            != WeatherRequestLocationKey(location)
        invalidateOutstandingLoad()

        if changedLocation {
            pendingSolarEvents = nil
            if usesFreshOnlyState {
                applyScreenState(WeatherScreenState(location: location))
                if isShowingPlaceholderData { isShowingPlaceholderData = false }
                if lastRefreshError != nil { lastRefreshError = nil }
            } else {
                var preview = snapshot
                preview.location = location
                applyScreenState(WeatherScreenState(preview: preview))
            }
        } else if self.location != location {
            self.location = location
        }

        snapshot.location = location
        preferences.saveLastLocation(location)
    }

    func selectAndRefresh(_ location: WeatherLocation) {
        select(location)
        Task {
            await refresh(trigger: .locationChange)
        }
    }

    func setCurrentLocation(_ location: WeatherLocation) {
        var location = location
        location.isCurrentLocation = true

        if let index = savedLocations.firstIndex(where: { $0.isCurrentLocation }) {
            savedLocations[index] = location
            if index != 0 {
                let updated = savedLocations.remove(at: index)
                savedLocations.insert(updated, at: 0)
            }
        } else {
            savedLocations.insert(location, at: 0)
        }

        persistLocations()
        select(location)
    }

    func setCurrentLocationAndRefresh(_ location: WeatherLocation) {
        setCurrentLocation(location)
        Task {
            await refresh(trigger: .locationChange)
        }
    }

    func addLocation(_ location: WeatherLocation) {
        if let existing = savedLocations.first(where: {
            abs($0.latitude - location.latitude) < 0.001 &&
            abs($0.longitude - location.longitude) < 0.001
        }) {
            select(existing)
            return
        }

        savedLocations.append(location)
        persistLocations()
        select(location)
    }

    func addLocationAndRefresh(_ location: WeatherLocation) {
        addLocation(location)
        Task {
            await refresh(trigger: .locationChange)
        }
    }

    func renameLocation(_ location: WeatherLocation, to proposedName: String) {
        guard !location.isCurrentLocation,
              let index = savedLocations.firstIndex(where: { $0.id == location.id }) else {
            return
        }

        let trimmed = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        savedLocations[index].name = trimmed
        let renamed = savedLocations[index]
        persistLocations()

        if self.location.id == renamed.id {
            snapshot.location = renamed
            if self.location != renamed {
                self.location = renamed
            }
            preferences.saveLastLocation(renamed)
        }
    }

    func canMoveLocation(_ location: WeatherLocation, offset: Int) -> Bool {
        guard !location.isCurrentLocation,
              let index = savedLocations.firstIndex(where: { $0.id == location.id }) else {
            return false
        }

        let target = index + offset
        guard savedLocations.indices.contains(target) else { return false }

        return !savedLocations[target].isCurrentLocation
    }

    func moveLocation(_ location: WeatherLocation, offset: Int) {
        guard canMoveLocation(location, offset: offset),
              let index = savedLocations.firstIndex(where: { $0.id == location.id }) else {
            return
        }

        savedLocations.swapAt(index, index + offset)
        persistLocations()
    }

    func removeLocation(_ location: WeatherLocation) {
        guard !location.isCurrentLocation else { return }

        let wasSelected = self.location.id == location.id
        savedLocations.removeAll { $0.id == location.id }
        persistLocations()

        if wasSelected, let fallback = savedLocations.first {
            selectAndRefresh(fallback)
        }
    }

    func clearRefreshError() {
        if lastRefreshError != nil {
            lastRefreshError = nil
        }
    }

    private func invalidateOutstandingLoad() {
        activeLoad?.cancel()
        activeLoad = nil
        loadGeneration += 1
        if isRefreshing { isRefreshing = false }
        if isRefreshInFlight { isRefreshInFlight = false }
    }

    func prepareForInactivity(at date: Date? = nil) {
        inactiveAt = date ?? freshnessPolicy.now()
        if !isScreenMasked {
            isScreenMasked = true
        }
    }

    func prepareForActive(at date: Date? = nil) {
        let now = date ?? freshnessPolicy.now()
        if let inactiveAt, freshnessPolicy.isLongResume(since: inactiveAt, now: now) {
            invalidateOutstandingLoad()
            pendingSolarEvents = nil
            applyScreenState(WeatherScreenState(location: location))
            if isShowingPlaceholderData { isShowingPlaceholderData = false }
            if lastRefreshError != nil { lastRefreshError = nil }
        } else if usesFreshOnlyState, inactiveAt != nil {
            // A brief interruption keeps only products still inside their reuse
            // caps. The rest show as loading because the activation refresh
            // that follows will check them again.
            let previous = screenState
            var next = previous
            next.clearWeather()
            next.identity = previous.identity
            next.routeRevision = previous.routeRevision
            next.timeZoneIdentifier = previous.timeZoneIdentifier
            next.radar = previous.radar
            retainReusableProducts(from: previous, into: &next, now: now)
            applyScreenState(next)
        }
        inactiveAt = nil
        if isScreenMasked {
            isScreenMasked = false
        }
        if usesFreshOnlyState, current.isLoading, !isHoldingReveal {
            isHoldingReveal = true
        }
    }

    /// Ages values out while the app stays in the foreground, using each
    /// product's source validity. Returns true when a product that was showing
    /// a value no longer has one, so the caller can start a refresh.
    @discardableResult
    func expireProducts(at date: Date? = nil) -> Bool {
        guard usesFreshOnlyState else { return false }
        let now = date ?? freshnessPolicy.now()
        var didExpireAnyValue = false

        if case let .available(activeAlerts, metadata) = alerts {
            let filtered = activeAlerts.filter { alert in
                alert.expiresAt.map { $0 > now } ?? true
            }
            if filtered.count != activeAlerts.count {
                alerts = .available(filtered, metadata)
                if !usesFreshOnlyState {
                    snapshot.alerts = filtered
                }
            }
        }

        func expire<Value: Equatable & Sendable>(
            _ keyPath: ReferenceWritableKeyPath<WeatherStore, WeatherProductState<Value>>,
            product: WeatherProduct,
            timeZoneIdentifier: String? = nil
        ) {
            let existing = self[keyPath: keyPath]
            let updated = freshnessPolicy.refreshedState(
                existing,
                for: product,
                now: now,
                timeZoneIdentifier: timeZoneIdentifier,
                scope: .display
            )
            guard updated != existing else { return }
            self[keyPath: keyPath] = updated
            if existing.value != nil && updated.value == nil {
                didExpireAnyValue = true
            }
        }

        expire(\.current, product: .currentConditions)
        expire(\.hourly, product: .hourlyForecast)
        expire(\.daily, product: .dailyForecast)
        expire(\.alerts, product: .alerts)
        expire(\.minutePrecipitation, product: .minutePrecipitation)
        expire(\.uvIndex, product: .uvIndex)
        expire(\.solarEvents, product: .solarEvents, timeZoneIdentifier: timeZoneIdentifier)

        return didExpireAnyValue
    }

    private func applyScreenState(_ newValue: WeatherScreenState) {
        if location != newValue.location { location = newValue.location }
        if refreshIdentity != newValue.identity { refreshIdentity = newValue.identity }
        if routeRevision != newValue.routeRevision { routeRevision = newValue.routeRevision }
        if timeZoneIdentifier != newValue.timeZoneIdentifier {
            timeZoneIdentifier = newValue.timeZoneIdentifier
        }
        if current != newValue.current { current = newValue.current }
        if hourly != newValue.hourly { hourly = newValue.hourly }
        if daily != newValue.daily { daily = newValue.daily }
        if alerts != newValue.alerts { alerts = newValue.alerts }
        if minutePrecipitation != newValue.minutePrecipitation {
            minutePrecipitation = newValue.minutePrecipitation
        }
        if uvIndex != newValue.uvIndex { uvIndex = newValue.uvIndex }
        if solarEvents != newValue.solarEvents { solarEvents = newValue.solarEvents }
        if !radar.isEquivalent(to: newValue.radar) { radar = newValue.radar }
    }

    /// Copies products from `previous` that are still inside their reuse caps.
    /// Everything else keeps the loading state it was reset to.
    private func retainReusableProducts(
        from previous: WeatherScreenState,
        into target: inout WeatherScreenState,
        now: Date
    ) {
        func reusable<Value>(
            _ state: WeatherProductState<Value>,
            _ product: WeatherProduct
        ) -> Bool {
            guard let validation = state.validation else { return false }
            return freshnessPolicy.isFresh(
                validation,
                for: product,
                now: now,
                timeZoneIdentifier: previous.timeZoneIdentifier
            )
        }

        if reusable(previous.current, .currentConditions) { target.current = previous.current }
        if reusable(previous.hourly, .hourlyForecast) { target.hourly = previous.hourly }
        if reusable(previous.daily, .dailyForecast) { target.daily = previous.daily }
        if reusable(previous.alerts, .alerts) { target.alerts = previous.alerts }
        if reusable(previous.minutePrecipitation, .minutePrecipitation) {
            target.minutePrecipitation = previous.minutePrecipitation
        }
        if reusable(previous.uvIndex, .uvIndex) { target.uvIndex = previous.uvIndex }
        if reusable(previous.solarEvents, .solarEvents) {
            target.solarEvents = previous.solarEvents
            if target.timeZoneIdentifier == nil {
                target.timeZoneIdentifier = previous.timeZoneIdentifier
            }
        }
    }

    private func resolvePendingProducts(with message: String) {
        if !usesFreshOnlyState {
            let pendingProducts = snapshot.availability
                .filter { $0.value.isLoading }
                .map(\.key)

            if !pendingProducts.isEmpty {
                var updated = snapshot
                for product in pendingProducts {
                    updated.availability[product] = .unavailable(message)
                }
                snapshot = updated
            }
        }

        if current.isLoading {
            current = .unavailable(message)
        }
        if hourly.isLoading {
            hourly = .unavailable(message)
        }
        if daily.isLoading {
            daily = .unavailable(message)
        }
        if alerts.isLoading {
            alerts = .unavailable(message)
        }
        if minutePrecipitation.isLoading {
            minutePrecipitation = .unavailable(message)
        }
        if uvIndex.isLoading {
            uvIndex = .unavailable(message)
        }
        if solarEvents.isLoading {
            solarEvents = .unavailable(message)
        }
    }

    private func persistLocations() {
        preferences.saveSavedLocations(savedLocations)
    }

    private func apply(
        _ update: WeatherProductUpdate
    ) {
        guard isRefreshInFlight,
              update.identity == refreshIdentity,
              update.identity.locationKey == WeatherRequestLocationKey(location) else {
            return
        }

        let now = freshnessPolicy.now()
        switch update.event {
        case let .routeRevision(revision, newTimeZoneIdentifier):
            // Forecasts from a superseded grid route are discarded; the provider
            // refetches them on the new route. Current conditions come from a
            // station observation and remain valid across a grid remapping.
            if let currentRevision = routeRevision,
               currentRevision != revision {
                if hourly != .loading { hourly = .loading }
                if daily != .loading { daily = .loading }
                if !usesFreshOnlyState {
                    snapshot.availability[.hourlyForecast] = .loading
                    snapshot.availability[.dailyForecast] = .loading
                }
            }
            if routeRevision != revision {
                routeRevision = revision
            }
            if timeZoneIdentifier != newTimeZoneIdentifier {
                timeZoneIdentifier = newTimeZoneIdentifier
            }
            if let pendingSolarEvents, let newTimeZoneIdentifier {
                self.pendingSolarEvents = nil
                let state = freshnessPolicy.refreshedState(
                    pendingSolarEvents,
                    for: .solarEvents,
                    now: now,
                    timeZoneIdentifier: newTimeZoneIdentifier
                )
                if solarEvents != state { solarEvents = state }
                if !usesFreshOnlyState {
                    snapshot.solar = state.value
                    snapshot.availability[.solarEvents] = state.availability
                }
            }

        case let .current(incoming):
            let state = usesFreshOnlyState
                ? freshnessPolicy.refreshedState(incoming, for: .currentConditions, now: now)
                : incoming
            if current != state { current = state }
            if !usesFreshOnlyState {
                snapshot.availability[.currentConditions] = state.availability
                if let value = state.value {
                    snapshot.current = value
                }
            }
            if state.value != nil {
                if isShowingPlaceholderData { isShowingPlaceholderData = false }
                if isRefreshing { isRefreshing = false }
            }

        case let .hourly(incoming):
            guard acceptsRouteRevision(update.sourceRevision) else { return }
            let state = usesFreshOnlyState
                ? freshnessPolicy.refreshedState(incoming, for: .hourlyForecast, now: now)
                : incoming
            if hourly != state { hourly = state }
            if !usesFreshOnlyState {
                snapshot.availability[.hourlyForecast] = state.availability
                if let value = state.value {
                    snapshot.hourly = value
                }
            }
            if state.value != nil {
                if isShowingPlaceholderData { isShowingPlaceholderData = false }
                if isRefreshing { isRefreshing = false }
            }

        case let .daily(incoming):
            guard acceptsRouteRevision(update.sourceRevision) else { return }
            let state = usesFreshOnlyState
                ? freshnessPolicy.refreshedState(incoming, for: .dailyForecast, now: now)
                : incoming
            if daily != state { daily = state }
            if !usesFreshOnlyState {
                snapshot.availability[.dailyForecast] = state.availability
                if let value = state.value {
                    snapshot.daily = value
                }
            }
            if state.value != nil {
                if isShowingPlaceholderData { isShowingPlaceholderData = false }
                if isRefreshing { isRefreshing = false }
            }

        case let .alerts(incoming):
            let state = usesFreshOnlyState
                ? freshnessPolicy.refreshedState(incoming, for: .alerts, now: now)
                : incoming
            if alerts != state { alerts = state }
            if !usesFreshOnlyState {
                snapshot.availability[.alerts] = state.availability
                if let value = state.value {
                    snapshot.alerts = value
                }
            }

        case let .minutePrecipitation(incoming):
            let state = usesFreshOnlyState
                ? freshnessPolicy.refreshedState(incoming, for: .minutePrecipitation, now: now)
                : incoming
            if minutePrecipitation != state { minutePrecipitation = state }
            if !usesFreshOnlyState {
                snapshot.availability[.minutePrecipitation] = state.availability
                if let value = state.value {
                    snapshot.minutePrecipitation = value
                }
            }

        case let .uvIndex(incoming):
            let state = usesFreshOnlyState
                ? freshnessPolicy.refreshedState(incoming, for: .uvIndex, now: now)
                : incoming
            if uvIndex != state { uvIndex = state }
            if !usesFreshOnlyState {
                snapshot.availability[.uvIndex] = state.availability
            }

        case let .solarEvents(incoming):
            if usesFreshOnlyState,
               case .available = incoming,
               timeZoneIdentifier == nil {
                pendingSolarEvents = incoming
                return
            }
            pendingSolarEvents = nil
            let state = usesFreshOnlyState
                ? freshnessPolicy.refreshedState(
                    incoming,
                    for: .solarEvents,
                    now: now,
                    timeZoneIdentifier: timeZoneIdentifier
                )
                : incoming
            if solarEvents != state { solarEvents = state }
            if !usesFreshOnlyState {
                snapshot.availability[.solarEvents] = state.availability
                snapshot.solar = state.value
            }

        case let .radar(state):
            if !radar.isEquivalent(to: state) { radar = state }
            if !usesFreshOnlyState {
                snapshot.availability[.radar] = state.availability
            }

        case .terminal:
            if pendingSolarEvents != nil {
                pendingSolarEvents = nil
                let unavailable: WeatherProductState<SolarWeather> = .unavailable(
                    "The local date for sunrise and sunset could not be verified."
                )
                if solarEvents != unavailable { solarEvents = unavailable }
                if !usesFreshOnlyState {
                    snapshot.availability[.solarEvents] = unavailable.availability
                }
            }
            resolvePendingProducts(with: "This weather product did not return a usable result.")
            if isRefreshInFlight { isRefreshInFlight = false }
            if isRefreshing { isRefreshing = false }
            activeLoad = nil
            if !didMarkCoreCompletion {
                didMarkCoreCompletion = true
                WeatherInstrumentation.mark("Weather core products complete")
            }
            WeatherInstrumentation.mark("Weather owned refresh complete")
        }
        markFreshnessMilestones()
        if isHoldingReveal, isReadyToReveal {
            releaseReveal()
        }
    }

    private func acceptsRouteRevision(_ revision: String?) -> Bool {
        guard let revision else { return true }
        if let currentRevision = routeRevision,
           currentRevision != revision {
            return false
        }
        if routeRevision == nil {
            routeRevision = revision
        }
        return true
    }

    private func markFreshnessMilestones() {
        guard usesFreshOnlyState else { return }
        let hasFreshSection = [
            current.availability,
            hourly.availability,
            daily.availability,
            alerts.availability,
            minutePrecipitation.availability,
            uvIndex.availability,
            solarEvents.availability
        ].contains(.available)
        if hasFreshSection, !didMarkFirstFreshSection {
            didMarkFirstFreshSection = true
            WeatherInstrumentation.mark("First fresh weather section")
        }
        if current.availability == .available, !didMarkFreshCurrent {
            didMarkFreshCurrent = true
            WeatherInstrumentation.mark("First fresh current conditions")
        }

        let coreProductsResolved = !current.isLoading
            && !hourly.isLoading
            && !daily.isLoading
            && !alerts.isLoading
        if coreProductsResolved, !didMarkCoreCompletion {
            didMarkCoreCompletion = true
            WeatherInstrumentation.mark("Weather core products complete")
        }
    }
}

private extension WeatherValidationMetadata {
    static let unvalidated = WeatherValidationMetadata(
        provider: .mock,
        validatedAt: .distantPast
    )
}
