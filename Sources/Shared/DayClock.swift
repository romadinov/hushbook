import Foundation
import Observation
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// "Now" for screens that count days. Moves on when the day changes (midnight, time zone change), when the app comes
/// back to the front, and every minute, so a screen left open overnight or an app resumed in the morning doesn't keep
/// showing (or marking) yesterday.
@MainActor @Observable
final class DayClock {
    static let shared = DayClock()
    private(set) var now = Date()

    private init() {
        #if os(iOS)
        let names: [Notification.Name] = [UIApplication.significantTimeChangeNotification, UIApplication.willEnterForegroundNotification,
                                          UIApplication.didBecomeActiveNotification, .NSCalendarDayChanged]
        #else
        let names: [Notification.Name] = [.NSCalendarDayChanged, NSApplication.didBecomeActiveNotification, .NSSystemClockDidChange]
        #endif
        for name in names {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { DayClock.shared.tick() }
            }
        }
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            MainActor.assumeIsolated { DayClock.shared.tick() }
        }
    }

    /// Only a new day changes `now`, so the screens that use it redraw once a day, not every tick.
    func tick() {
        let date = Date()
        if !Calendar.current.isDate(date, inSameDayAs: now) { now = date }
    }
}
