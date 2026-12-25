import SwiftUI

struct LocationMenu<Content: View>: View {
    @Environment(WeatherStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var showingSearch = false

    @ViewBuilder let label: () -> Content

    var body: some View {
        let currentLocation = store.location

        Menu {
            Section {
                ForEach(store.savedLocations) { location in
                    Button {
                        store.selectAndRefresh(location)
                    } label: {
                        if WeatherRequestLocationKey(location)
                            == WeatherRequestLocationKey(currentLocation) {
                            Label(location.displayName, systemImage: "checkmark")
                        } else {
                            Label(
                                location.displayName,
                                systemImage: location.isCurrentLocation ? "location.fill" : "mappin"
                            )
                        }
                    }
                }
            }

            Section {
                Button {
                    showingSearch = true
                } label: {
                    Label("Add a Place…", systemImage: "plus")
                }

                Button {
                    router.selectedTab = .settings
                } label: {
                    Label("Manage Places", systemImage: "list.bullet")
                }
            }
        } label: {
            label()
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Location: \(currentLocation.displayName)")
        .accessibilityHint("Choose or add a place")
        .sheet(isPresented: $showingSearch) {
            NavigationStack {
                LocationSearchView()
            }
            .environment(store)
        }
    }
}
