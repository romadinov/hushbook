import Foundation
import CoreLocation
import WeatherKit

/// The weather where and when an entry was written, as Day One shows it ("14° Partly Cloudy"). Stored inside the
/// sealed entry, like the location.
struct EntryWeather: Codable, Hashable, Sendable {
    var celsius: Double
    var condition: String    // e.g. "Partly Cloudy"
    var symbol: String       // SF Symbol, e.g. "cloud.sun"
    var humidity: Double?    // 0…1
    var windKPH: Double?

    /// In the user's units: "14°C" or "57°F".
    var temperature: String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    var title: String { condition.isEmpty ? temperature : "\(temperature) \(condition)" }

    /// The weather at `location` at `date`, from Apple Weather: the current conditions for an entry written now,
    /// the nearest hour for one written earlier (e.g. a quick note imported later). Nil if it can't be had (offline,
    /// WeatherKit not set up for this app, or a date before Apple Weather's history).
    static func at(_ location: CLLocation, on date: Date = .now) async -> EntryWeather? {
        let service = WeatherService.shared
        do {
            if abs(date.timeIntervalSinceNow) < 30 * 60 {
                let w = try await service.weather(for: location, including: .current)
                return EntryWeather(celsius: w.temperature.converted(to: .celsius).value, condition: w.condition.description,
                                    symbol: w.symbolName, humidity: w.humidity,
                                    windKPH: w.wind.speed.converted(to: .kilometersPerHour).value)
            }
            let hours = try await service.weather(for: location, including: .hourly(startDate: date.addingTimeInterval(-3600),
                                                                                  endDate: date.addingTimeInterval(3600)))
            guard let h = hours.min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) })
            else { return nil }
            return EntryWeather(celsius: h.temperature.converted(to: .celsius).value, condition: h.condition.description,
                                symbol: h.symbolName, humidity: h.humidity,
                                windKPH: h.wind.speed.converted(to: .kilometersPerHour).value)
        } catch {
            return nil
        }
    }

    /// Day One's `weatherCode` ("partly-cloudy-night", "rain", …) as an SF Symbol.
    static func symbol(dayOneCode code: String) -> String {
        let night = code.contains("night")
        switch code {
        case let c where c.contains("thunder"): return "cloud.bolt.rain"
        case let c where c.contains("sleet"): return "cloud.sleet"
        case let c where c.contains("snow"): return "cloud.snow"
        case let c where c.contains("hail"): return "cloud.hail"
        case let c where c.contains("drizzle"): return "cloud.drizzle"
        case let c where c.contains("rain") || c.contains("shower"): return "cloud.rain"
        case let c where c.contains("fog") || c.contains("haz") || c.contains("mist"): return "cloud.fog"
        case let c where c.contains("wind"): return "wind"
        case let c where c.contains("partly") || c.contains("mostly-clear"): return night ? "cloud.moon" : "cloud.sun"
        case let c where c.contains("cloud") || c.contains("overcast"): return "cloud"
        default: return night ? "moon.stars" : "sun.max"
        }
    }
}
