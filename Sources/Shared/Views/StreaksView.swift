import SwiftUI

/// Days in a row for each streak, with the money it has saved. Streaks are sealed and synced like entries.
struct StreaksView: View {
    @Environment(DiaryStore.self) private var store
    @State private var editing: Streak?
    @State private var toStartOver: Streak?
    @State private var toDelete: Streak?

    var body: some View {
        Group {
            if store.streaks.isEmpty {
                ContentUnavailableView {
                    Label("No Streaks", systemImage: "flame")
                } description: {
                    Text("Count days in a row, and the money they save.")
                } actions: {
                    Button("Add Streak") { editing = newStreak() }.buttonStyle(.borderedProminent)
                }
            } else {
                // Redraws at midnight, when the day counts change.
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                            ForEach(store.streaks) { streak in
                                StreakCard(streak: streak, now: context.date) { store.toggleMark(streak, on: context.date) }
                                    .contentShape(RoundedRectangle(cornerRadius: 16))
                                    .onTapGesture { editing = streak }
                                    .contextMenu { menu(streak) }
                                    .overlay(alignment: .topTrailing) {
                                        Menu { menu(streak) } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                                            .menuStyle(.button).buttonStyle(.borderless).fixedSize().padding(12)
                                    }
                            }
                            Button { editing = newStreak() } label: {
                                Label("Add Streak", systemImage: "plus")
                                    .frame(maxWidth: .infinity, minHeight: 120)
                                    .background(RoundedRectangle(cornerRadius: 16).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6])))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.accent)
                        }
                        .padding(16)
                        #if os(iOS)
                        .padding(.bottom, 90)   // clear of the search field at the bottom
                        #endif
                    }
                }
            }
        }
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

    private func newStreak() -> Streak {
        Streak(start: Calendar.current.startOfDay(for: .now))
    }
}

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
            HStack {
                Text("\(streak.countsMarkedDays ? "Counting from" : "Since") \(streak.start, format: .dateTime.day().month(.abbreviated).year())")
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
                    DatePicker(streak.countsMarkedDays ? "Counting from" : "Since", selection: $streak.start,
                               in: ...Date.now, displayedComponents: .date)
                } footer: {
                    Text(streak.countsMarkedDays
                         ? "Counts only the days you mark: with Mark Today, from an entry's menu, or by holding a day in the calendar (right-click on Mac)."
                         : "Counts every day since the start, until you start over.")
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
