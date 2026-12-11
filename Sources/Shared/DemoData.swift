#if DEBUG
import SwiftUI
import CoreLocation

/// Debug screenshots with a demo diary that never syncs:
/// - Simulator: `SIMCTL_CHILD_HUSHBOOK_DEMO=list|calendar|media|editor|new|quicknote|quicknote-import|weather`
/// - Mac: `HUSHBOOK_DEMO=list HUSHBOOK_DATA_DIR=/tmp/x HUSHBOOK_SNAPSHOT=/tmp/x.png Hushbook` (needs its own data folder)
extension DiaryStore {
    static var demoMode: String? {
        let env = ProcessInfo.processInfo.environment
        #if os(macOS)
        guard env["HUSHBOOK_DATA_DIR"] != nil else { return nil }   // never seed the real diary
        #endif
        return env["HUSHBOOK_DEMO"]
    }

    func seedDemo() async {
        if local.loadVault() == nil { await createDiary(password: "demo-demo") }
        else { _ = await unlock(password: "demo-demo") }
        if Self.demoMode?.hasPrefix("quicknote") == true { await demoQuickNote(); return }
        if streaks.isEmpty {
            let day = { (ago: Int) in Calendar.current.date(byAdding: .day, value: -ago, to: Calendar.current.startOfDay(for: .now))! }
            var pt = Streak(name: "Pt", symbol: "leaf", start: day(10),
                            savings: .init(amount: 65, everyDays: 2, currency: "AUD"))
            pt.past = [Streak.Run(start: day(60), end: day(10))]
            save(pt)
            var run = Streak(name: "Morning run", symbol: "figure.walk", start: day(20), counting: .markedDays)
            for ago in [0, 1, 3, 5, 8, 9, 12] { run.toggleMark(day(ago)) }
            run.savings = .init(amount: 10, everyDays: 1, currency: "AUD")
            run.weekly = true
            save(run)
            let ahead = { (n: Int) in Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: .now))! }
            save(Streak(name: "Holiday", symbol: "airplane", counting: .daysTill, target: ahead(23)))
            save(Streak(name: "Anna's birthday", symbol: "birthday.cake", counting: .daysTill, target: ahead(-300), yearly: true))
            print("demo streaks: Pt \(pt.days()) days, \(pt.saved()) saved; Morning run \(run.days()) marked days, \(run.saved()) saved")
        }
        guard saved.isEmpty else { return }
        let samples: [(Int, String, [String], Bool, CGColor?)] = [
            (0, "Quiet morning\nCoffee on the balcony before anyone woke up. The light over the bay was soft and grey, and for once my head was quiet too.", ["morning", "gratitude"], true, CGColor(srgbRed: 0.2, green: 0.7, blue: 0.75, alpha: 1)),
            (0, "Things I didn't say\nI wanted to tell him how much that conversation hurt. Maybe next week.", ["private"], false, nil),
            (1, "Long walk\nTen kilometres along the coast. Thinking about the job offer — the money is good but the hours would eat everything else.", ["walk", "work"], false, CGColor(srgbRed: 0.95, green: 0.55, blue: 0.2, alpha: 1)),
            (3, "Dinner with Anna\nWe laughed until the waiter brought the bill twice.", ["friends"], true, CGColor(srgbRed: 0.95, green: 0.3, blue: 0.45, alpha: 1)),
            (9, "Monday\nToo many meetings. Wrote nothing worth keeping, except this.", ["work"], false, nil),
            (24, "Rainy weekend\nFinished the novel. The ending was better than I expected.", ["reading"], false, CGColor(srgbRed: 0.35, green: 0.35, blue: 0.85, alpha: 1)),
        ]
        for (ago, text, tags, star, color) in samples {
            var ids: [UUID] = []
            if let color, let data = Self.swatch(color), let id = await addPhoto(data) { ids.append(id) }
            var e = newDraft(date: Calendar.current.date(byAdding: .day, value: -ago, to: .now)!.addingTimeInterval(Double(-ago * 1300)), photoIDs: ids)
            e.text = text; e.tags = tags; e.starred = star
            let places = [("Mordialloc Beach", "Mordialloc VIC", -38.0057, 145.0868), ("66 Ormond Ave", "Mitcham VIC", -37.8166, 145.1932),
                          ("Brighton Beach", "Brighton VIC", -37.9177, 144.9867), ("Lygon St", "Carlton VIC", -37.7990, 144.9670)]
            if ago % 2 == 0 || ago == 3 {
                let p = places[ago % places.count]
                e.location = EntryLocation(latitude: p.2, longitude: p.3, name: p.0, locality: p.1, country: "Australia")
                if Self.demoMode != "weather" { e.weather = EntryWeather(celsius: 14 + Double(ago % 9), condition: ago % 3 == 0 ? "Partly Cloudy" : "Clear",
                                         symbol: ago % 3 == 0 ? "cloud.sun" : "sun.max", humidity: 0.62, windKPH: 17) }
            }
            save(e)
        }
        if Self.demoMode == "weather" {   // located entries start without weather; the unlock fills it in
            await addMissingWeather()
            for e in saved { print("\(e.title): \(e.location?.shortTitle ?? "-") \(e.weather?.title ?? "-")") }
        }
    }

    /// "quicknote": the quick note sheet over the lock screen. "quicknote-import": a note sealed while locked, then unlocked.
    private func demoQuickNote() async {
        try? await Task.sleep(for: .seconds(1))   // the unlock records the drop box key
        lock()
        let text = "Can't sleep\nWriting this without unlocking anything. It goes straight into the diary."
        if Self.demoMode == "quicknote-import" {
            let photo = Self.swatch(CGColor(srgbRed: 0.3, green: 0.6, blue: 0.9, alpha: 1)).flatMap { Images.normalized($0) }
            let here = EntryLocation(latitude: -38.0057, longitude: 145.0868)   // bare coordinates, named and given weather on import
            let ok = await addQuickNote(text: text, photos: photo.map { [QuickNote.Photo(jpeg: $0)] } ?? [], location: here)
            print("quick note sealed: \(ok), waiting: \(local.allQuickNotes().count)")
            _ = await unlock(password: "demo-demo")
            try? await Task.sleep(for: .seconds(1))
            print("after unlock waiting: \(local.allQuickNotes().count), top entry: \(entries.first?.title ?? "-") photos: \(entries.first?.photoIDs.count ?? 0)")
            print("place: \(entries.first?.location?.title ?? "-"), weather now: \(entries.first?.weather?.title ?? "-")")
            let past = await EntryWeather.at(CLLocation(latitude: here.latitude, longitude: here.longitude), on: .now.addingTimeInterval(-3 * 86400))
            print("weather 3 days ago: \(past?.title ?? "-")")
        } else {
            QuickNoteDraft.shared.text = text
            QuickNoteDraft.shared.isPresented = true
        }
    }

    /// `HUSHBOOK_DEMO_AUDIO=/path.m4a`: attach that recording to the first entry with a photo (it gets transcribed).
    func seedDemoVoiceNote() async -> UUID? {
        guard let path = ProcessInfo.processInfo.environment["HUSHBOOK_DEMO_AUDIO"],
              var entry = saved.first(where: { !$0.photoIDs.isEmpty }) else { return nil }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString).\((path as NSString).pathExtension)")
        try? FileManager.default.copyItem(atPath: path, toPath: copy.path)
        let duration = Double((try? AudioSamples.load16k(copy).count) ?? 0) / 16_000
        guard let note = await addVoiceNote(file: copy, duration: duration, entryID: entry.id) else { return nil }
        entry.audio.append(note)
        save(entry)
        return entry.id
    }

    private static func swatch(_ color: CGColor) -> Data? {
        guard let ctx = CGContext(data: nil, width: 600, height: 450, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(color); ctx.fill(CGRect(x: 0, y: 0, width: 600, height: 450))
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.35)); ctx.fillEllipse(in: CGRect(x: 380, y: 260, width: 120, height: 120))
        return ctx.makeImage().flatMap { Images.jpeg($0, quality: 0.9) }
    }
}
#endif
