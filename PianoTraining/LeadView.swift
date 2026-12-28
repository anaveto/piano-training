import SwiftUI

/// The page before Lead sheets: how a tune with chord symbols is played, in which keys, and which tunes come.
struct LeadView: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    @State private var showsProgress = false
    @State private var showsSettings = false
    @State private var started = false
    @State private var byPedal = false
    @Stored var settings

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    private var own: Leads { settings.leads }
    private var hasExercises: Bool { (settings.autoLeads || !own.list.isEmpty) && !LeadBook.shared.takes(own).isEmpty }

    var body: some View {
        VStack(spacing: 24) {
            PaperList {
                LeadStart(course: course)
                tunes
                if !settings.autoLeads || own.chosen { ways }
                if !settings.autoLeads { how }
                if !statistics.allTime(.leads).isEmpty {
                    Section("Errors by way of playing") {
                        ErrorsView(subject: .leads, rows: settings.leadsErrors, color: settings.color(.wrong), showsProgress: $showsProgress, fallsBack: true).padding(.vertical, 6)
                    }
                }
                LeadBeat()
            }
            .font(.title3)
            StartButton(settings: settings, isDisabled: !hasExercises, isCovered: showsProgress || showsSettings) { (byPedal, started) = ($0, true) }
        }
        .onPaper()
        .navigationTitle("Lead sheets")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) {
            course.adopt(settings)
        }
        .toolbar { AboutButton(.leads, settings); SettingsButton(shows: $showsSettings) }
        .sheet(isPresented: $showsSettings) { SettingsMenu(subject: course.subject) }
        .sheet(isPresented: $showsProgress) { ProgressSheet(subject: .leads, color: settings.color(.wrong)) }
        .navigationDestination(isPresented: $started) { SightReadingView(player, statistics, course, settings, waiting: settings.waitForPedal && !byPedal) }
        .onAppear {
            // Another training may have changed them since this page was made.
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
                Toggle("Only tunes of some levels", "Off: tunes of every level come.", isOn: $settings.leads.byLevel).padding(.vertical, 6)
                if own.byLevel { Levels(.tunes, .lead, $settings.leads.levelLow, $settings.leads.levelHigh).padding(.vertical, 6) }
            }
        } footer: { Text("\(count) exercise\(count == 1 ? "" : "s") from \(tunes) tune\(tunes == 1 ? "" : "s") to choose from") }
    }

    @ViewBuilder private var ways: some View {
        ForEach(LeadWay.Group.allCases, id: \.self) { group in
            Section(group.rawValue) {
                ForEach(LeadWay.allCases.filter { $0.group == group }) { way in
                    Toggle(way.name, way.details, isOn: Binding { own.ways.contains(way) } set: { _ in settings.leads.ways.formSymmetricDifference([way]) }).padding(.vertical, 4)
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
            Toggle("Show the notes of the chords", "The chords are written out in notes. Off: only their symbols, and the notes are shown after you played them.", isOn: $settings.leads.showsNotes).padding(.vertical, 6)
            OwnAccompaniments(own: $settings.harmony.own, chosen: $settings.leads.accompaniment, all: settings.harmony.own, way: LeadWay.left.name)
            Menued(.order, Technique.Order.allCases, $settings.leads.order, \.rawValue)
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
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                    ForEach(book.styles, id: \.self) { style in
                        Chip(title: style, on: own.styles.contains(style)) { settings.leads.styles.formSymmetricDifference([style]) }
                    }
                }
                .padding(.vertical, 6)
            } header: { Text("Styles") } footer: { Text("“Swing” is on where the score says so, or where the tune is known as swing. Tap it to have a tune played and graded the other way.") }
            Section {
                if !own.tunes.isEmpty { Button("Clear the choice: all come") { settings.leads.tunes = [] }.padding(.vertical, 6) }
                ForEach(found, id: \.id) { tune in
                    HStack(spacing: 16) {
                        Button { settings.leads.tunes.formSymmetricDifference([tune.id]) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(tune.title).foregroundStyle(Color.primary)
                                    Text([tune.by, tune.year ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")).font(.callout).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if own.tunes.contains(tune.id) { Image(systemName: "checkmark").bold().foregroundStyle(Color.accentColor) }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(own.tunes.contains(tune.id) ? .isSelected : [])
                        if tune.canSwing { Chip(title: "Swing", on: own.isSwung(tune)) { settings.leads.turnSwing(of: tune) }.frame(width: 84).accessibilityLabel("Swing, \(tune.title)") }
                    }
                }
            } header: { Text("\(found.count) tune\(found.count == 1 ? "" : "s")") } footer: { Text("Jazz standards from MuseScore, their chords compared with those of the collection iRb; the other tunes from OpenEWLD.") }
        }
        .font(.title3)
        .navigationTitle("Tunes")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title or composer")
    }
}

/// What the start page of Lead sheets begins with.
struct LeadStart: Rowed {
    let course: Course
    @Stored var settings

    var rows: some Part {
                Section {
                    Toggle(.automatic, isOn: $settings.autoLeads).padding(.vertical, 6)
                    When(settings.autoLeads, "Automatic") {
                        OnStart { CourseView(course: course).padding(.vertical, 6) }
                        OnStart { Number(.target, usual: Settings.first.leadsTarget, $settings.leadsTarget, 10...100) { "\($0)% right" }.padding(.vertical, 6) }
                        Toggle(.chosen, isOn: $settings.leads.chosen).padding(.vertical, 6)
                    }
                } footer: {
                    Text(settings.autoLeads ? "Eight bars of a tune with its chord symbols, in all keys. In a new key the chords are written out; later they appear once you have played them. Tempo and tunes get harder as you improve."
                         : "Every chosen way in every chosen key. Tunes come at random; chosen ones from beginning to end.")
                }
    }
}

/// The beat and the strictness on that page.
struct LeadBeat: Rowed {
    @Stored var settings

    var rows: some Part {
                Section {
                    When(!settings.autoLeads, "Automatic", "off") { Number(.tempo, usual: nil, $settings.leads.tempo, 20...300, step: 2) { "\($0) quarter notes a minute" }.padding(.vertical, 6) }
                    OnStart { Toggle(.metronome, isOn: $settings.metronome).padding(.vertical, 6) }
                    OnStart { MetronomeVolume().padding(.vertical, 6) }
                    Toggle(.tune, isOn: $settings.leads.tune).padding(.vertical, 6)
                    Toggle(.bass, isOn: $settings.leads.bass).padding(.vertical, 6)
                    Toggle(.listen, isOn: $settings.leads.listens).padding(.vertical, 6)
                    OnStart { Waits(settings: $settings) }
                } header: { Text("Beat") }
                Section("Strictness") {
                    OnStart { Number(.timing, usual: Settings.first.leads.timing, $settings.leads.timing, 10...300, step: 10) { "\($0) ms early or late" }.padding(.vertical, 6) }
                    OnStart { Toggle(.noteLength, isOn: $settings.leads.judgeLength).padding(.vertical, 6) }
                    OnStart { Toggle(.octave, isOn: $settings.leads.exact).padding(.vertical, 6) }
                }
                Section("Sheet music") { NoteColors(settings: $settings) }
    }
}
