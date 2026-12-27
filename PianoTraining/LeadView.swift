import SwiftUI

/// The page before Lead sheets: how a tune with chord symbols is played, in which keys, and which tunes come.
struct LeadView: View {
    @Environment(Midi.self) private var midi
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @State private var settings = Settings.load()

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var own: Leads { settings.leads }
    private var hasExercises: Bool { (settings.autoLeads || !own.list.isEmpty) && !LeadBook.shared.takes(own).isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                Section {
                    Toggle("Automatic", isOn: $settings.autoLeads).padding(.vertical, 6)
                    if settings.autoLeads {
                        CourseView(course: course).padding(.vertical, 6)
                        Number("Target", $settings.leadsTarget, 10...100) { "\($0) % right" }.padding(.vertical, 6)
                        Toggle("Only what is chosen", isOn: $settings.leads.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text(settings.autoLeads ? "Eight bars of a tune with its chord symbols, in all keys. In a new key the notes of the chords stand there; then they appear once they are played. Tempo and tunes get harder with what is right."
                         : "Every chosen way in every chosen key. Tunes come by chance; chosen ones from beginning to end.")
                }
                tunes
                if !settings.autoLeads || own.chosen { ways }
                if !settings.autoLeads { how }
                if !statistics.allTime(.leads).isEmpty {
                    Section("Errors by way of playing") {
                        ErrorsView(subject: .leads, rows: settings.leadsErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                Section {
                    if !settings.autoLeads { Number("Tempo", $settings.leads.tempo, 20...300, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    Toggle("Metronome", isOn: $settings.metronome).padding(.vertical, 6)
                    Swing(swing: $settings.leads.swing)
                    Toggle("The app plays the bass where the chords have no root", isOn: $settings.leads.bass).padding(.vertical, 6)
                    Toggle("Listen to each exercise first", isOn: $settings.leads.listens).padding(.vertical, 6)
                    Number("Wait between exercises", $settings.gap, 0...64) { counted($0, "beat") }.padding(.vertical, 6)
                    Toggle("Wait for the \(pedalNames[settings.pedal] ?? "") pedal to start", isOn: $settings.waitForPedal).padding(.vertical, 6)
                } header: { Text("Beat") }
                Section("Strictness") {
                    Number("Right up to", $settings.leads.timing, 10...300, step: 10) { "\($0) ms early or late" }.padding(.vertical, 6)
                    Toggle("Note length", isOn: $settings.leads.judgeLength).padding(.vertical, 6)
                    Toggle("The octave of the chords has to be right, also without their notes", isOn: $settings.leads.exact).padding(.vertical, 6)
                }
                Section("Sheet music") { Toggle("Note colors", isOn: $settings.noteColors).padding(.vertical, 6) }
            }
            .font(.title3)
            Button {
                byPedal = false
                started = true
            } label: {
                Text("Start").font(.title).frame(maxWidth: 400).padding(.vertical, 12)
            }
            .buttonStyle(.main)
            .disabled(!hasExercises)
            .padding(.bottom, 48)
        }
        .background(Color.paper)
        .navigationTitle("Lead sheets")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            settings.save()
            course.adopt(settings)
            midi.pedal = settings.pedal
        }
        .toolbar { AboutButton(.leads, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsSheet(course: course, settings: $settings) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .leads, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            // Another training may have changed them since this page was made.
            settings = .load()
            midi.pedal = settings.pedal
            midi.onPedal = {
                guard hasExercises, !showsProgress, !showsSettings else { return }
                byPedal = true
                started = true
            }
        }
    }

    @ViewBuilder private var tunes: some View {
        let takes = LeadBook.shared.takes(own), count = takes.count, tunes = Set(takes.map { LeadBook.shared.all[$0].tune }).count
        Section {
            NavigationLink {
                TunesPage(settings: $settings)
            } label: {
                LabeledContent("Tunes") { Text(own.tunes.isEmpty ? own.styles.isEmpty ? "All" : own.styles.sorted().joined(separator: ", ") : "\(own.tunes.count) chosen") }.padding(.vertical, 6)
            }
            if !settings.autoLeads {
                Toggle("By difficulty", isOn: $settings.leads.byLevel).padding(.vertical, 6)
                if own.byLevel {
                    Number("From", $settings.leads.lowest, 1...own.highest) { "\($0)" }.padding(.vertical, 6)
                    Number("To", $settings.leads.highest, own.lowest...10) { "\($0)" }.padding(.vertical, 6)
                }
            }
        } footer: { Text("\(count) exercise\(count == 1 ? "" : "s") from \(tunes) tune\(tunes == 1 ? "" : "s") to choose from") }
    }

    @ViewBuilder private var ways: some View {
        ForEach(LeadWay.Group.allCases, id: \.self) { group in
            Section(group.rawValue) {
                ForEach(LeadWay.allCases.filter { $0.group == group }) { way in
                    Toggle(isOn: Binding { own.ways.contains(way) } set: { _ in settings.leads.ways.formSymmetricDifference([way]) }) {
                        Text(way.name)
                        Text(way.details).font(.callout).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        Section {
            HStack(spacing: 24) {
                Button("All") { settings.leads.keys = Set(-7...7) }
                Button("None") { settings.leads.keys = [] }
            }
            .buttonStyle(.borderless)
            .padding(.vertical, 6)
            HStack(spacing: 6) {
                ForEach(-7...7, id: \.self) { sharps in
                    Chip(title: sharps == 0 ? "–" : "\(abs(sharps))\(sharps > 0 ? "♯" : "♭")", on: own.keys.contains(sharps)) { settings.leads.keys.formSymmetricDifference([sharps]) }
                        .accessibilityLabel(Leads.signs(sharps))
                }
            }
            .padding(.vertical, 6)
        } header: { Text("Keys") } footer: { Text("By their signs: a tune in minor comes in the minor key.") }
    }

    @ViewBuilder private var how: some View {
        Section("How") {
            Toggle("Show the notes of the chords", isOn: $settings.leads.showsNotes).padding(.vertical, 6)
            OwnAccompaniments(own: $settings.harmony.own, chosen: $settings.leads.accompaniment, all: settings.harmony.own, way: LeadWay.left.name)
            Menued("From key to key", Technique.Order.allCases, $settings.leads.order, \.rawValue)
        }
    }
}

/// Which tunes come: some styles, or single ones; all where nothing is chosen.
struct TunesPage: View {
    @Binding var settings: Settings
    @State private var search = ""

    var body: some View {
        let book = LeadBook.shared, own = settings.leads
        let found = book.tunes.filter { (own.styles.isEmpty || !own.styles.isDisjoint(with: $0.styles)) && (search.isEmpty || $0.title.localizedStandardContains(search) || $0.by.localizedStandardContains(search)) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        PaperList {
            Section("Styles") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                    ForEach(book.styles, id: \.self) { style in
                        Chip(title: style, on: own.styles.contains(style)) { settings.leads.styles.formSymmetricDifference([style]) }
                    }
                }
                .padding(.vertical, 6)
            }
            Section {
                if !own.tunes.isEmpty { Button("Choose none, so that all come") { settings.leads.tunes = [] }.padding(.vertical, 6) }
                ForEach(found, id: \.id) { tune in
                    Button { settings.leads.tunes.formSymmetricDifference([tune.id]) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(tune.title).foregroundStyle(Color.primary)
                                Text([tune.by, tune.year ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.callout).foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            if own.tunes.contains(tune.id) { Image(systemName: "checkmark").bold() }
                        }
                    }
                    .accessibilityAddTraits(own.tunes.contains(tune.id) ? .isSelected : [])
                }
            } header: { Text("\(found.count) tune\(found.count == 1 ? "" : "s")") } footer: { Text("Jazz standards from MuseScore, their chords compared with those of the collection iRb; the other tunes from OpenEWLD.") }
        }
        .font(.title3)
        .navigationTitle("Tunes")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title or composer")
    }
}
