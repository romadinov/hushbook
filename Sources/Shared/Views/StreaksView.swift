import SwiftUI

/// Days in a row for each streak, with the money it has saved. Streaks are sealed and synced like entries.
struct StreaksView: View {
    @Environment(DiaryStore.self) private var store
    @State private var editing: Streak?
    @State private var showing: Streak?
    @State private var toStartOver: Streak?
    @State private var toDelete: Streak?
    @State private var editingTill: Streak?
    @State private var tillToDelete: Streak?

    var body: some View {
        Group {
            if store.streaks.isEmpty {
                ContentUnavailableView {
                    Label("No Streaks", systemImage: "flame")
                } description: {
                    Text("Count days in a row and the money they save, or the days till a date.")
                } actions: {
                    Button("Add Streak") { editing = newStreak() }.buttonStyle(.borderedProminent)
                    Button("Add Days Till") { editingTill = newDaysTill() }.buttonStyle(.bordered)
                }
            } else {
                // Redraws when the day changes (midnight, or the app coming back in the morning).
                let context = Today(date: DayClock.shared.now)
                Group {
                    let streaks = store.streaks.filter { !$0.isDaysTill }
                    let tills = daysTill(on: context.date)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if !tills.isEmpty { Text("Streaks").font(.title2.bold()) }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                                ForEach(streaks) { streak in
                                    StreakCard(streak: streak, now: context.date) { store.toggleMark(streak, on: context.date) }
                                        .contentShape(RoundedRectangle(cornerRadius: 16))
                                        .onTapGesture { showing = streak }
                                        .contextMenu { menu(streak) }
                                        .overlay(alignment: .topTrailing) {
                                            Menu { menu(streak) } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                                                .menuStyle(.button).buttonStyle(.borderless).fixedSize().padding(12)
                                        }
                                }
                                addCard("Add Streak", height: 120) { editing = newStreak() }
                            }
                            Text("Days Till").font(.title2.bold()).padding(.top, 14)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                                ForEach(tills) { till in
                                    DaysTillCard(till: till, now: context.date)
                                        .contentShape(RoundedRectangle(cornerRadius: 16))
                                        .onTapGesture { editingTill = till }
                                        .contextMenu { tillMenu(till) }
                                        .overlay(alignment: .topTrailing) {
                                            Menu { tillMenu(till) } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                                                .menuStyle(.button).buttonStyle(.borderless).fixedSize().padding(12)
                                        }
                                }
                                addCard("Add Days Till", height: 100) { editingTill = newDaysTill() }
                            }
                        }
                        .padding(16)
                        #if os(iOS)
                        .padding(.bottom, 90)   // clear of the search field at the bottom
                        #endif
                    }
                }
            }
        }
        .sheet(item: $editingTill) { till in
            DaysTillEditor(till: till, isNew: !store.streaks.contains { $0.id == till.id }) { store.save($0) }
        }
        .confirmationDialog("Delete this countdown?", isPresented: Binding(get: { tillToDelete != nil }, set: { if !$0 { tillToDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let tillToDelete { store.delete(tillToDelete) } }
        } message: {
            Text("It is deleted on all your devices.")
        }
        .sheet(item: $showing) { streak in StreakDetail(id: streak.id) }
        #if DEBUG
        .task {   // HUSHBOOK_DEMO_OPEN=<name>: open that streak's screen in a demo diary
            if let name = ProcessInfo.processInfo.environment["HUSHBOOK_DEMO_OPEN"], DiaryStore.demoScreen != nil {
                try? await Task.sleep(for: .seconds(1))
                showing = store.streaks.first { $0.name == name }
            }
        }
        #endif
        .sheet(item: $editing) { streak in
            StreakEditor(streak: streak, isNew: !store.streaks.contains { $0.id == streak.id }) { store.save($0) }
        }
        .confirmationDialog("Start this streak over?", isPresented: Binding(get: { toStartOver != nil }, set: { if !$0 { toStartOver = nil } }),
                            titleVisibility: .visible) {
            Button("Start Over Today", role: .destructive) {
                if var s = toStartOver { s.startOver(); store.save(s) }
            }
        } message: {
            Text("The current run is kept in its history and still counts toward the total saved.")
        }
        .confirmationDialog("Delete this streak?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Streak", role: .destructive) { if let toDelete { store.delete(toDelete) } }
        } message: {
            Text("Its history is deleted on all your devices.")
        }
    }

    @ViewBuilder private func menu(_ streak: Streak) -> some View {
        Button { editing = streak } label: { Label("Edit…", systemImage: "pencil") }
        Button { toStartOver = streak } label: { Label("Start Over…", systemImage: "arrow.counterclockwise") }
        Divider()
        Button(role: .destructive) { toDelete = streak } label: { Label("Delete…", systemImage: "trash") }
    }

    @ViewBuilder private func tillMenu(_ till: Streak) -> some View {
        Button { editingTill = till } label: { Label("Edit…", systemImage: "pencil") }
        Divider()
        Button(role: .destructive) { tillToDelete = till } label: { Label("Delete…", systemImage: "trash") }
    }

    private func addCard(_ title: String, height: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .frame(maxWidth: .infinity, minHeight: height)
                .background(RoundedRectangle(cornerRadius: 16).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6])))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
    }

    /// Soonest first.
    private func daysTill(on now: Date) -> [Streak] {
        store.streaks.filter(\.isDaysTill).sorted { a, b in
            let (x, y) = (a.daysLeft(on: now) ?? Int.max, b.daysLeft(on: now) ?? Int.max)
            return x != y ? x < y : a.name < b.name
        }
    }

    private func newDaysTill() -> Streak {
        let cal = Calendar.current
        return Streak(symbol: "calendar", counting: .daysTill,
                      target: cal.date(byAdding: .day, value: 30, to: cal.startOfDay(for: .now))!)
    }

    private func newStreak() -> Streak {
        Streak(start: Calendar.current.startOfDay(for: .now))
    }
}

private struct Today { let date: Date }

private struct StreakCard: View {
    let streak: Streak
    let now: Date
    let onMarkToday: () -> Void

    var body: some View {
        let days = streak.days(on: now)
        VStack(alignment: .leading, spacing: 10) {
            Label(streak.name.isEmpty ? "Streak" : streak.name, systemImage: streak.symbol)
                .font(.headline)
                .foregroundStyle(Theme.accent)
                .padding(.trailing, 30)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(days, format: .number).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                Text(days == 1 ? "day" : "days").font(.title3).foregroundStyle(.secondary)
            }
            if let savings = streak.savings {
                let total = streak.savedInTotal(on: now)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Saved \(streak.saved(on: now), format: .currency(code: savings.currency).precision(.fractionLength(0...2)))")
                        .font(.title3.weight(.semibold))
                    if !streak.past.isEmpty, total != streak.saved(on: now) {
                        Text("\(total, format: .currency(code: savings.currency).precision(.fractionLength(0...2))) in total")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            if streak.countsMarkedDays {
                let marked = streak.isMarked(now)
                Button(action: onMarkToday) {
                    Label(marked ? "Marked Today" : "Mark Today", systemImage: marked ? "star.fill" : "star")
                }
                .buttonStyle(.bordered)
                .tint(Theme.accent)
            }
            if streak.weekly == true { WeekLine(streak: streak, now: now) }
            HStack {
                if !streak.countsMarkedDays { Text("Since \(streak.start, format: .dateTime.day().month(.abbreviated).year())") }
                Spacer()
                if !streak.past.isEmpty { Text("Best \(streak.best(on: now)) days") }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Days left till a date: "12 days", "Today", or "3 days ago" once it has passed.
private struct DaysTillCard: View {
    let till: Streak
    let now: Date

    var body: some View {
        let left = till.daysLeft(on: now) ?? 0
        VStack(alignment: .leading, spacing: 8) {
            Label(till.name.isEmpty ? "Days Till" : till.name, systemImage: till.symbol)
                .font(.headline)
                .foregroundStyle(Theme.accent)
                .padding(.trailing, 30)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if left == 0 {
                    Text("Today").font(.system(size: 40, weight: .bold, design: .rounded))
                } else {
                    Text(abs(left), format: .number).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(abs(left) == 1 ? "day" : "days").font(.title3).foregroundStyle(.secondary)
                    if left < 0 { Text("ago").font(.title3).foregroundStyle(.secondary) }
                }
            }
            if let next = till.nextTarget(after: now) {
                HStack(spacing: 4) {
                    Text(next, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                    if till.yearly == true { Image(systemName: "repeat").imageScale(.small) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accent.opacity(left < 0 ? 0.04 : 0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct DaysTillEditor: View {
    @State var till: Streak
    let isNew: Bool
    let onSave: (Streak) -> Void
    @Environment(\.dismiss) private var dismiss

    static let symbols = ["calendar", "gift", "airplane", "birthday.cake", "heart", "star", "flag.checkered", "graduationcap", "house", "sun.max"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $till.name)
                    Picker("Symbol", selection: $till.symbol) {
                        ForEach(Self.symbols, id: \.self) { Image(systemName: $0).tag($0) }
                    }
                }
                Section {
                    DatePicker("Date", selection: Binding(get: { till.target ?? .now }, set: { till.target = Calendar.current.startOfDay(for: $0) }),
                               displayedComponents: .date)
                    Toggle("Every year", isOn: Binding(get: { till.yearly == true }, set: { till.yearly = $0 ? true : nil }))
                } footer: {
                    if let left = till.daysLeft() {
                        Text(left == 0 ? "That's today." : left > 0 ? "\(left) day\(left == 1 ? "" : "s") to go." : "That was \(-left) day\(left == -1 ? "" : "s") ago.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New Days Till" : "Edit Days Till")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Add" : "Save") {
                        var t = till
                        t.name = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(t)
                        dismiss()
                    }
                    .disabled(till.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 280)
        #endif
    }
}

/// "3 this week · 2 days till next week"
private struct WeekLine: View {
    let streak: Streak
    let now: Date

    var body: some View {
        let done = streak.daysThisWeek(on: now)
        let left = Streak.daysTillNextWeek(from: now)
        HStack(spacing: 6) {
            Image(systemName: "calendar.badge.clock")
            Text("\(done) this week")
            Text("·")
            Text("\(left) day\(left == 1 ? "" : "s") till next week")
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

private struct StreakEditor: View {
    @State var streak: Streak
    let isNew: Bool
    let onSave: (Streak) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var tracksMoney: Bool
    @State private var amount: Decimal
    @State private var everyDays: Int
    @State private var currency: String

    static let symbols = ["flame", "leaf", "drop", "heart", "moon.zzz", "figure.walk", "dumbbell", "book", "nosign", "star"]

    init(streak: Streak, isNew: Bool, onSave: @escaping (Streak) -> Void) {
        _streak = State(initialValue: streak)
        self.isNew = isNew
        self.onSave = onSave
        _tracksMoney = State(initialValue: streak.savings != nil)
        _amount = State(initialValue: streak.savings?.amount ?? 0)
        _everyDays = State(initialValue: streak.savings?.everyDays ?? 1)
        _currency = State(initialValue: streak.savings?.currency ?? Locale.current.currency?.identifier ?? "USD")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $streak.name)
                    Picker("Symbol", selection: $streak.symbol) {
                        ForEach(Self.symbols, id: \.self) { Image(systemName: $0).tag($0) }
                    }
                }
                Section {
                    Picker("Counts", selection: Binding(get: { streak.counting ?? .everyDay },
                                                        set: { streak.counting = $0 == .everyDay ? nil : $0 })) {
                        Text("Every day").tag(Streak.Counting.everyDay)
                        Text("Marked days").tag(Streak.Counting.markedDays)
                    }
                    .pickerStyle(.segmented)
                    if !streak.countsMarkedDays {
                        DatePicker("Since", selection: $streak.start, in: ...Date.now, displayedComponents: .date)
                    }
                } footer: {
                    Text(streak.countsMarkedDays
                         ? "Counts the days you mark: tap them in the streak's calendar, use Mark Today, or mark them from an entry's menu."
                         : "Counts every day since the start, until you start over.")
                }
                Section {
                    Toggle("Show this week", isOn: Binding(get: { streak.weekly == true }, set: { streak.weekly = $0 ? true : nil }))
                } footer: {
                    Text("Shows the days counted this week and the days till next week begins.")
                }
                Section {
                    Toggle("Count money saved", isOn: $tracksMoney)
                    if tracksMoney {
                        TextField("Amount", value: $amount, format: .currency(code: currency))
                        Stepper("Every \(everyDays) \(streak.countsMarkedDays ? "marked " : "")day\(everyDays == 1 ? "" : "s")",
                                value: $everyDays, in: 1...365)
                    }
                } footer: {
                    if tracksMoney, amount > 0 {
                        Text("\(amount, format: .currency(code: currency)) for every \(everyDays == 1 ? "day" : "\(everyDays) days")\(streak.countsMarkedDays ? " marked" : " in a row").")
                    }
                }
                if !streak.past.isEmpty {
                    Section("Earlier runs") {
                        ForEach(streak.past.reversed(), id: \.self) { run in
                            LabeledContent("\(run.start, format: .dateTime.day().month(.abbreviated).year()) – \(run.end, format: .dateTime.day().month(.abbreviated).year())",
                                           value: "\(run.days) days")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New Streak" : "Edit Streak")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Add" : "Save") {
                        var s = streak
                        s.name = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        s.savings = tracksMoney && amount > 0 ? Streak.Savings(amount: amount, everyDays: everyDays, currency: currency) : nil
                        onSave(s)
                        dismiss()
                    }
                    .disabled(streak.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 380)
        #endif
    }
}

/// One streak: its count and savings above its own calendar. For a streak that counts marked days, tapping a day
/// marks or unmarks it.
private struct StreakDetail: View {
    @Environment(DiaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var editing: Streak?
    @State private var confirmStartOver = false
    @State private var confirmDelete = false
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)!.start

    var body: some View {
        let today = DayClock.shared.now   // redraws when the day changes
        NavigationStack {
            if let streak = store.streaks.first(where: { $0.id == id }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        summary(streak, now: today)
                        Text(streak.countsMarkedDays ? "Tap a day to mark it, or tap again to unmark it."
                                                     : "Every day since the start counts. To pick days yourself, choose Edit and set Counts to Marked days.")
                            .font(.footnote).foregroundStyle(.secondary)
                        monthBar
                        StreakMonth(month: month, streak: streak, today: today) { store.toggleMark(streak, on: $0) }
                            .id(month)
                    }
                    .padding(20)
                }
                .navigationTitle(streak.name)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button { editing = streak } label: { Label("Edit…", systemImage: "pencil") }
                            Button { confirmStartOver = true } label: { Label("Start Over…", systemImage: "arrow.counterclockwise") }
                            Divider()
                            Button(role: .destructive) { confirmDelete = true } label: { Label("Delete…", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle") }
                    }
                }
                .sheet(item: $editing) { s in StreakEditor(streak: s, isNew: false) { store.save($0) } }
                .confirmationDialog("Start this streak over?", isPresented: $confirmStartOver, titleVisibility: .visible) {
                    Button("Start Over Today", role: .destructive) { var s = streak; s.startOver(); store.save(s) }
                } message: {
                    Text("The current run is kept in its history and still counts toward the total saved.")
                }
                .confirmationDialog("Delete this streak?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete Streak", role: .destructive) { store.delete(streak); dismiss() }
                }
            } else {
                ContentUnavailableView("Streak Deleted", systemImage: "flame")
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 520, minHeight: 640)
        #endif
    }

    private func summary(_ streak: Streak, now: Date) -> some View {
        let days = streak.days(on: now)
        return VStack(alignment: .leading, spacing: 8) {
            Label(streak.name, systemImage: streak.symbol).font(.headline).foregroundStyle(Theme.accent)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(days, format: .number).font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit()
                Text(days == 1 ? "day" : "days").font(.title2).foregroundStyle(.secondary)
            }
            if let savings = streak.savings {
                let money = FloatingPointFormatStyle<Double>.Currency(code: savings.currency).precision(.fractionLength(0...2))
                Text("Saved \(NSDecimalNumber(decimal: streak.saved(on: now)).doubleValue, format: money)")
                    .font(.title2.weight(.semibold))
                if !streak.past.isEmpty {
                    Text("\(NSDecimalNumber(decimal: streak.savedInTotal(on: now)).doubleValue, format: money) in total")
                        .foregroundStyle(.secondary)
                }
                if let next = streak.daysToNextSaving {
                    Text("Next \(NSDecimalNumber(decimal: savings.amount).doubleValue, format: money) after \(next) more \(streak.countsMarkedDays ? "marked " : "")day\(next == 1 ? "" : "s")")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if streak.weekly == true { WeekLine(streak: streak, now: now) }
            HStack {
                if !streak.countsMarkedDays { Text("Since \(streak.start, format: .dateTime.day().month(.abbreviated).year())") }
                if !streak.past.isEmpty { Spacer(); Text("Best \(streak.best(on: now)) days") }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// ‹ month › and Today: any month back, none after this one.
    private var monthBar: some View {
        let cal = Calendar.current
        let current = cal.dateInterval(of: .month, for: DayClock.shared.now)!.start
        return HStack(spacing: 16) {
            Button { month = cal.date(byAdding: .month, value: -1, to: month)! } label: { Image(systemName: "chevron.left") }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Text(month.formatted(.dateTime.month(.wide).year())).font(.title3.bold()).frame(maxWidth: .infinity)
            Button { month = cal.date(byAdding: .month, value: 1, to: month)! } label: { Image(systemName: "chevron.right") }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(month >= current)
            Button("Today") { month = current }.disabled(month == current)
        }
        .font(.title3)
        .buttonStyle(.borderless)
    }
}

private struct StreakMonth: View {
    let month: Date
    let streak: Streak
    let today: Date
    let onToggle: (Date) -> Void

    var body: some View {
        let cal = Calendar.current
        let count = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
        let symbols = cal.veryShortWeekdaySymbols
        let ordered = Array(symbols[(cal.firstWeekday - 1)...] + symbols[..<(cal.firstWeekday - 1)])
        let dates = (0..<count).map { cal.date(byAdding: .day, value: $0, to: month)! }
        let counted = dates.filter { streak.counts($0, now: today) }.count
        VStack(alignment: .leading, spacing: 10) {
            Text(counted == 0 ? "No days this month" : "\(counted) day\(counted == 1 ? "" : "s") this month")
                .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(ordered.indices, id: \.self) { i in
                    Text(ordered[i]).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(7..<(7 + lead + count), id: \.self) { slot in
                    let day = slot - 7 - lead
                    if day < 0 {
                        Color.clear.frame(height: 40)
                    } else {
                        let date = dates[day]
                        let on = streak.counts(date, now: today)
                        let future = date > today
                        ZStack {
                            if on { Circle().fill(Theme.accent) }
                            else if cal.isDate(date, inSameDayAs: today) { Circle().stroke(Theme.accent, lineWidth: 1.5) }
                            Text("\(day + 1)")
                                .font(.subheadline.weight(on ? .bold : .regular))
                                .foregroundStyle(on ? Color.white : future ? Color.secondary.opacity(0.5) : Color.primary)
                        }
                        .frame(width: 40, height: 40)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { if streak.countsMarkedDays && !future { onToggle(date) } }
                    }
                }
            }
        }
    }
}
