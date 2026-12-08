import SwiftUI
import MapKit
import WeatherKit

/// The small map in an entry: a pin, the place name and the weather. Tapping opens a larger, movable map.
struct LocationCard: View {
    let location: EntryLocation
    var weather: EntryWeather?
    var height: CGFloat = 150
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Map(initialPosition: .region(MKCoordinateRegion(center: location.coordinate,
                                                            latitudinalMeters: 900, longitudinalMeters: 900)),
                interactionModes: []) {
                Marker(location.shortTitle, coordinate: location.coordinate).tint(Theme.accent)
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { expanded = true }
            HStack(spacing: 12) {
                Label(location.title, systemImage: "mappin.and.ellipse").lineLimit(1)
                Spacer(minLength: 0)
                if let weather {
                    Label(weather.title, systemImage: weather.symbol).lineLimit(1).fixedSize()
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .sheet(isPresented: $expanded) { LocationDetail(location: location, weather: weather) }
    }
}

/// A compact row for the iPhone editor, where the text needs the room: thumbnail map and place name.
struct LocationRow: View {
    let location: EntryLocation
    @State private var expanded = false

    var body: some View {
        Button { expanded = true } label: {
            HStack(spacing: 10) {
                Map(initialPosition: .region(MKCoordinateRegion(center: location.coordinate,
                                                                latitudinalMeters: 1200, longitudinalMeters: 1200)),
                    interactionModes: []) {
                    Marker("", coordinate: location.coordinate).tint(Theme.accent)
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .allowsHitTesting(false)
                Text(location.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $expanded) { LocationDetail(location: location) }
    }
}

private struct LocationDetail: View {
    let location: EntryLocation
    var weather: EntryWeather?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Map(initialPosition: .region(MKCoordinateRegion(center: location.coordinate,
                                                            latitudinalMeters: 2000, longitudinalMeters: 2000))) {
                Marker(location.shortTitle, coordinate: location.coordinate).tint(Theme.accent)
            }
            .safeAreaInset(edge: .bottom) { if let weather { WeatherPanel(weather: weather) } }
            .navigationTitle(location.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Open in Maps") {
                        let item = MKMapItem(location: CLLocation(latitude: location.latitude, longitude: location.longitude),
                                             address: nil)
                        item.name = location.shortTitle
                        item.openInMaps()
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 480)
        #endif
    }
}

/// Day One's Map view: every entry with a location as a pin (its photo, if it has one).
struct EntriesMap: View {
    @Environment(DiaryStore.self) private var store
    let entries: [Entry]
    let onOpen: (Entry) -> Void

    var body: some View {
        let located = entries.filter { $0.location != nil }
        if located.isEmpty {
            ContentUnavailableView("No Places Yet", systemImage: "map",
                                   description: Text("New entries remember where you wrote them."))
        } else {
            Map(initialPosition: .automatic) {
                ForEach(located) { entry in
                    Annotation(entry.title.isEmpty ? entry.date.formatted(date: .abbreviated, time: .omitted) : entry.title,
                               coordinate: entry.location!.coordinate) {
                        // Annotation content is hosted outside this view tree: pass the store on explicitly.
                        Pin(entry: entry).environment(store).onTapGesture { onOpen(entry) }
                    }
                }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
        }
    }

    private struct Pin: View {
        let entry: Entry

        var body: some View {
            Group {
                if let photo = entry.photoIDs.first {
                    PhotoThumb(id: photo, side: 40, cornerRadius: 20)
                } else {
                    Text(entry.date.formatted(.dateTime.day()))
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Theme.accent, in: Circle())
                }
            }
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 2, y: 1)
        }
    }
}

/// The weather of an entry in detail, with the Apple Weather attribution WeatherKit requires.
private struct WeatherPanel: View {
    let weather: EntryWeather
    @Environment(\.colorScheme) private var colorScheme
    @State private var attribution: WeatherAttribution?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: weather.symbol).font(.title2).symbolRenderingMode(.multicolor)
            VStack(alignment: .leading, spacing: 2) {
                Text(weather.title).font(.headline)
                Text(details).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let attribution {
                VStack(alignment: .trailing, spacing: 2) {
                    AsyncImage(url: colorScheme == .dark ? attribution.combinedMarkDarkURL : attribution.combinedMarkLightURL) {
                        $0.resizable().scaledToFit()
                    } placeholder: { Color.clear }
                    .frame(height: 12)
                    Link("Other data sources", destination: attribution.legalPageURL).font(.caption2)
                }
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(12)
        .task { attribution = try? await WeatherService.shared.attribution }
    }

    private var details: String {
        var parts: [String] = []
        if let h = weather.humidity { parts.append("Humidity \(h.formatted(.percent.precision(.fractionLength(0))))") }
        if let w = weather.windKPH {
            parts.append("Wind " + Measurement(value: w, unit: UnitSpeed.kilometersPerHour)
                .formatted(.measurement(width: .abbreviated, usage: .wind, numberFormatStyle: .number.precision(.fractionLength(0)))))
        }
        return parts.joined(separator: " · ")
    }
}
