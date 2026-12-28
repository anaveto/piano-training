import SwiftUI

/// What the app did or leaves out, and the button that changes it.
struct Said: View {
    let text: String, button: String, act: () -> Void

    init(_ text: String, _ button: String, act: @escaping () -> Void) { (self.text, self.button, self.act) = (text, button, act) }

    var body: some View {
        HStack {
            Text(text).foregroundStyle(.secondary)
            Spacer()
            Button(button, action: act).buttonStyle(.borderless)
        }
    }
}

/// The pieces that Next pieces leaves out: swiped away, or read at sight.
struct SwipedView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var mine = Repertoire.shared

    var body: some View {
        PaperList {
            part("Swiped away", mine.unwanted)
            part("Read at sight", mine.seen)
            if mine.unwanted.isEmpty, mine.seen.isEmpty { Text("Nothing is swiped away.").foregroundStyle(.secondary) }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("Swiped away")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func part(_ name: String, _ ids: Set<String>) -> some View {
        let all = ids.map { id in (id: id, title: mine.list[id]?.title ?? mine[id]?.title ?? id, by: mine.list[id].map(mine.list.composer) ?? "") }.sorted { ($0.by, $0.title) < ($1.by, $1.title) }
        if !all.isEmpty {
            Section(name) {
                ForEach(all, id: \.id) { one in
                    NavigationLink { RepertoirePiece(player: player, statistics: statistics, course: course, id: one.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.title)
                                Text([one.by, mine.list[one.id]?.levels ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Bring back") { withAnimation { mine.bringBack(one.id) } }.buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
    }
}

/// The days on which a piece was played, and when it was begun and learned: all of it can be entered and changed, for any year.
struct DaysView: View {
    let id: String
    @State private var mine = Repertoire.shared
    @State private var day = Date.practice
    @State private var leaving: Date?

    var body: some View {
        PaperList {
            if let own = mine[id] {
                Section {
                    // Each range holds the date that is there, also one from a file that lies beyond the other.
                    date("Begun", \.begun, own, Date.distantPast...max(own.learned ?? .practice, own.begun ?? .distantPast))
                    date("Learned", \.learned, own, min(own.begun.map(Calendar.current.startOfDay) ?? .distantPast, own.learned ?? .practice)...max(.practice, own.learned ?? .practice))
                } footer: { Text("From these two dates, Next pieces sees how long a piece took you. The five pieces learned last count, whatever the year.") }
                Section("Another day") {
                    DatePicker("Day", selection: $day, in: ...Date.practice, displayedComponents: .date)
                    Button("Add this day", systemImage: "plus.circle") { mine.played(id, on: Calendar.current.isDate(day, inSameDayAs: .practice) ? .practice : Calendar.current.startOfDay(for: day)) }.disabled(own.isPlayed(on: day))
                }
                if !own.played.isEmpty {
                    Section("Played on \(counted(own.played.count, "day"))") {
                        ForEach(own.played.sorted(by: >), id: \.self) { day in
                            Text(day.formatted(date: .long, time: .omitted)).deletes(day.formatted(date: .long, time: .omitted), "The piece no longer counts as played on that day.", id: day, leaving: $leaving) { mine.takeBack(id, day) }
                        }
                    }
                }
            }
        }
        .font(.title3)
        .background(Color.paper)
        .navigationTitle("Days and dates")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func date(_ name: String, _ part: WritableKeyPath<OwnPiece, Date?>, _ own: OwnPiece, _ range: ClosedRange<Date>) -> some View {
        let change = { (new: Date?) in
            var own = own
            own[keyPath: part] = new
            mine.put(own)
        }
        if let date = own[keyPath: part] {
            HStack {
                DatePicker(name, selection: Binding { date } set: { change($0) }, in: range, displayedComponents: .date)
                Button("Take the date away", systemImage: "xmark.circle") { change(nil) }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
        } else { LabeledContent(name) { Button("Set a date") { change(range.upperBound) }.buttonStyle(.borderless) } }
    }
}
