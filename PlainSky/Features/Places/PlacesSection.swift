import SwiftUI

/// Search, current location, and saved places. Shown at the top of Settings.
struct PlacesSection: View {
    @Environment(WeatherStore.self) private var store
    @State private var showingSearch = false
    @State private var locationService = LocationService()
    @State private var renameTarget: WeatherLocation?
    @State private var renameText = ""
    @State private var showingRename = false
    @State private var selectionFeedbackTrigger = 0

    var body: some View {
        VStack(spacing: WeatherTheme.sectionSpacing) {
            HeroSectionTitle("Places")

            Button {
                showingSearch = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(WeatherTheme.accent)
                        .accessibilityHidden(true)

                    Text("Search city or ZIP code")
                        .font(.body)
                        .foregroundStyle(WeatherTheme.secondaryText)

                    Spacer()
                }
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .weatherSurface(cornerRadius: 18)
            }
            .buttonStyle(.plain)

            currentLocationControl

            if let errorMessage = locationService.errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "location.slash.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)

                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }
                .padding(14)
                .weatherSurface(cornerRadius: 18)
                .accessibilityElement(children: .combine)
            }

            savedPlaces
        }
        .sheet(isPresented: $showingSearch) {
            NavigationStack {
                LocationSearchView()
            }
            .environment(store)
        }
        .alert("Rename Place", isPresented: $showingRename) {
            TextField("Place name", text: $renameText)

            Button("Cancel", role: .cancel) {
                renameTarget = nil
                renameText = ""
            }

            Button("Save") {
                if let renameTarget {
                    store.renameLocation(renameTarget, to: renameText)
                }
                self.renameTarget = nil
                renameText = ""
            }
        } message: {
            Text("This changes only the local label in your saved places.")
        }
        .onChange(of: locationService.currentLocation) { _, location in
            guard let location else { return }
            store.setCurrentLocationAndRefresh(location)
        }
    }

    private var currentLocationControl: some View {
        Button {
            locationService.requestCurrentLocation()
        } label: {
            WeatherCard {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(WeatherTheme.accent.opacity(0.12))
                            .frame(width: 42, height: 42)

                        if locationService.isResolving {
                            ProgressView()
                                .tint(WeatherTheme.accent)
                        } else {
                            Image(systemName: "location.fill")
                                .foregroundStyle(WeatherTheme.accent)
                                .accessibilityHidden(true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(
                            locationService.isResolving
                                ? "Updating current location…"
                                : "Update Current Location"
                        )
                        .font(.headline)
                        .foregroundStyle(WeatherTheme.primaryText)

                        if let current = store.savedLocations.first(where: { $0.isCurrentLocation }),
                           current.displayName != "Current Location" {
                            Text("Currently \(current.displayName)")
                                .font(.caption)
                                .foregroundStyle(WeatherTheme.secondaryText)
                        } else {
                            Text("Use your iPhone location for local weather")
                                .font(.caption)
                                .foregroundStyle(WeatherTheme.secondaryText)
                        }
                    }

                    Spacer()

                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(WeatherTheme.tertiaryText)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(locationService.isResolving)
        .accessibilityHint("Requests your current location and refreshes weather")
    }

    private var savedPlaces: some View {
        let selectedKey = WeatherRequestLocationKey(store.location)

        return WeatherCard {
            VStack(spacing: 0) {
                SectionHeader(title: "Saved places")
                    .padding(.bottom, 8)

                ForEach(Array(store.savedLocations.enumerated()), id: \.element.id) { index, location in
                    let isSelected = WeatherRequestLocationKey(location) == selectedKey
                    let isEditable = !location.isCurrentLocation
                    let canMoveUp = isEditable && store.canMoveLocation(location, offset: -1)
                    let canMoveDown = isEditable && store.canMoveLocation(location, offset: 1)

                    HStack(spacing: 4) {
                        Button {
                            selectionFeedbackTrigger += 1
                            store.selectAndRefresh(location)
                        } label: {
                            PlaceRow(
                                location: location,
                                isSelected: isSelected
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityHint(
                            isSelected
                                ? "Currently selected place"
                                : "Selects this place and refreshes weather"
                        )
                        .modifier(
                            PlaceRowActionsModifier(
                                isEditable: isEditable,
                                canMoveUp: canMoveUp,
                                canMoveDown: canMoveDown,
                                onRename: { beginRename(location) },
                                onMoveUp: { store.moveLocation(location, offset: -1) },
                                onMoveDown: { store.moveLocation(location, offset: 1) },
                                onRemove: { store.removeLocation(location) }
                            )
                        )

                        if isEditable {
                            Menu {
                                placeManagementActions(for: location)
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(WeatherTheme.secondaryText)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Manage \(location.name)")
                        }
                    }
                    .contextMenu {
                        if isEditable {
                            placeManagementActions(for: location)
                        }
                    }

                    if index < store.savedLocations.count - 1 {
                        Divider()
                            .overlay(WeatherTheme.divider)
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selectionFeedbackTrigger)
    }

    private func beginRename(_ location: WeatherLocation) {
        renameTarget = location
        renameText = location.name
        showingRename = true
    }

    @ViewBuilder
    private func placeManagementActions(for location: WeatherLocation) -> some View {
        Button {
            beginRename(location)
        } label: {
            Label("Rename", systemImage: "pencil")
        }

        Button {
            store.moveLocation(location, offset: -1)
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
        .disabled(!store.canMoveLocation(location, offset: -1))

        Button {
            store.moveLocation(location, offset: 1)
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        .disabled(!store.canMoveLocation(location, offset: 1))

        Divider()

        Button(role: .destructive) {
            store.removeLocation(location)
        } label: {
            Label("Remove", systemImage: "trash")
        }
    }
}

private struct PlaceRow: View {
    let location: WeatherLocation
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: location.isCurrentLocation ? "location.fill" : "mappin.circle.fill")
                .font(.title3)
                .foregroundStyle(isSelected ? WeatherTheme.accent : WeatherTheme.secondaryText)
                .frame(width: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(location.name)
                    .font(.headline)
                    .foregroundStyle(WeatherTheme.primaryText)

                if !location.region.isEmpty {
                    Text(location.region)
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                }
            }

            Spacer(minLength: 8)

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(WeatherTheme.accent)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

private struct PlaceRowActionsModifier: ViewModifier {
    let isEditable: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onRename: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onRemove: () -> Void

    func body(content: Content) -> some View {
        if isEditable {
            content
                .accessibilityAction(named: "Rename", onRename)
                .modifier(
                    OptionalAccessibilityAction(
                        isEnabled: canMoveUp,
                        name: "Move Up",
                        action: onMoveUp
                    )
                )
                .modifier(
                    OptionalAccessibilityAction(
                        isEnabled: canMoveDown,
                        name: "Move Down",
                        action: onMoveDown
                    )
                )
                .accessibilityAction(named: "Remove", onRemove)
        } else {
            content
        }
    }
}

private struct OptionalAccessibilityAction: ViewModifier {
    let isEnabled: Bool
    let name: String
    let action: () -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content.accessibilityAction(named: name, action)
        } else {
            content
        }
    }
}
