import SwiftUI

/// Side by side as another page offers it. The playings are laid on the piece only when it opens: a page that is drawn anew makes its links anew, too.
struct BesidePage: OpenPage {
    let player: Player
    let id: String
    private let make: @MainActor () -> SideBySide?
    @State private var kept = Kept()
    nonisolated var page: String { id }

    private final class Kept { var page: SideBySide? }

    init(piece id: String, player: Player) { (self.player, self.id, make) = (player, id, { Pieces.shared[id].map { SideBySide($0) } }) }
    init(solo: Performance, player: Player) { (self.player, id, make) = (player, "solo \(solo.id)", { SideBySide(solo) }) }

    var body: some View { if let page = opened { SideBySideView(page, player: player) } }

    private var opened: SideBySide? {
        if kept.page == nil { kept.page = make() }
        return kept.page
    }
}

/// Pianists play a piece, the user plays it after them, and where the two differ is seen and heard side by side.
struct SideBySideView: View {
    @Environment(Midi.self) private var midi
    @Stored private var settings
    let player: Player
    @State private var page: SideBySide
    @State private var video = Video()
    @State private var plate: Plate?
    @State private var chosen: Difference?
    /// The bars that the two buttons play.
    @State private var passage: Range<Int>?
    @State private var playing: Playing?
    @State private var finding: Finding?
    /// The video that was chosen last on YouTube's page.
    @State private var added: String?
    /// The chosen video whose notes are written down.
    @State private var writing: Recordings.Own?
    /// Who plays in one that the user added.
    @State private var naming: Recordings.Own?
    @State private var next: String?
    @State private var adds = false
    /// All places are on the list, not only the largest.
    @State private var isWhole = false
    @State private var isChoosing = false
    @State private var search = ""
    @State private var isNaming = false
    @State private var name = ""
    @State private var leaving: String?
    /// In per cent of the tempo in which it was played.
    @State private var tempo = 100

    /// `pace`: 1 as it was played, 0.5 at half its tempo.
    private struct Playing: Equatable { let who: SideBySide.Who, start: Double, from: Double, until: Double, bars: Range<Int>, pace: Double }
    private struct Finding: Identifiable { let id = UUID(), words: String, opens: URL? }
    private struct Compared: Equatable { let first: SideBySide.Who?, second: SideBySide.Who?, page: String, hasNotes: Bool }

    static let firstColor = Color(hex: 0x4F8FB8), secondColor = Color(hex: 0xD08A45)

    init(_ page: SideBySide, player: Player) {
        self.player = player
        _page = State(initialValue: page)
    }

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                pianists
                watching
                Number("Tempo", "Of all that sounds on this page, the video too, as a part of its own tempo.", usual: 100, $tempo, 25...100, step: 5) { "\($0)%" }.font(.title3)
                Text(advice).font(.title3).fixedSize(horizontal: false, vertical: true)
                if page.first != nil, page.takes[page.first!] != nil { comparison }
                forward
            }
            .padding(20)
        }
        .background(Color.paper)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adds) { RecordingView(piece: page.place, title: page.title, ground: page.ground, player: player) { page.reload($0.id) } }
        .sheet(item: $writing) { RecordingView(piece: page.sheet == nil ? nil : page.place, title: title, ground: page.sheet == nil ? nil : page.ground, player: player, entry: $0) { show($0) } }
        .sheet(item: $finding, onDismiss: found) { find in YouTubePage(title: title, words: find.words, opens: find.opens) { youtube, id in VideoChoice(page: page, youtube: youtube, video: id) { added = $0.id } } }
        .toolbar { if page.sheet == nil { ToolbarItem { Button("Rename", systemImage: "pencil") { (name, isNaming) = (title, true) } } } }
        .alert("Name of this tune", isPresented: $isNaming) {
            TextField("Name", text: $name)
            Button("Save") { page.performances.first.map { TuneNames.shared.rename($0, name) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Who plays", isPresented: Binding { naming != nil } set: { if !$0 { naming = nil } }, presenting: naming) { one in
            TextField("Name", text: $name)
            Button("Save") { Recordings.shared.change(one.id, player: name.trimmingCharacters(in: .whitespacesAndNewlines)); page.reload() }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $isChoosing) { everybody }
        .navigationDestination(item: $next) { Same(BesidePage(piece: $0, player: player)) }
        .task(id: Compared(first: page.first, second: page.second, page: page.id, hasNotes: page.performance(page.second)?.hasNotes == true)) { await page.load(); isWhole = false; chosen = page.differences.first; passage = chosen?.bars }
        .task { guard let sheet = page.sheet?.fitted else { return }; plate = await Task.detached(priority: .userInitiated) { try? Plate(sheet) }.value }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                let now = SightReader.now
                if let playing, now > playing.until { self.playing = nil }
                if isHeard { page.look(at: now, on: settings.room) }
            }
        }
        .onAppear {
            show()
            midi.onKey = { key, down, time, velocity in if isHeard { page.key(key, down, time, velocity) } }
            midi.onSustain = { down, time in page.sustain(down, time) }
        }
        .onDisappear { hush(); midi.onKey = nil; midi.onSustain = nil }
        .onChange(of: page.second) { show() }
        .onChange(of: tempo) { hush(); video.pace(Double(tempo) / 100) }
        .onChange(of: video.isPlaying) { if video.isPlaying { page.began(page.second); page.drop() } }
        .onChange(of: page.first) { if case .own = page.first { chosen = page.differences.first; passage = chosen?.bars } }
    }

    /// The user's keys are a playing of the piece: nothing else sounds, and no other page lies over this one. A tune without a score has nothing to lay them on until notes are there.
    private var isHeard: Bool { playing == nil && !video.isPlaying && !adds && finding == nil && writing == nil && (page.sheet != nil || page.performance(page.second)?.hasNotes != false) }

    private var title: String { page.sheet == nil ? page.performances.first.map(TuneNames.shared.title) ?? page.title : page.title }

    // MARK: The pianists

    /// Everybody who is there: this recording's own, or all of its tune.
    private var all: [Performance] { page.sheet == nil ? page.tune : page.performances }
    /// What stays open of a long list, about as much as the page shows at once; the rest comes on a tap.
    private static let open = 8

    /// What the user added or chose, the first of the others, and the one that is chosen further down.
    private var near: [Performance] {
        let own = all.prefix { page.entry($0) != nil }, others = all.dropFirst(own.count)
        return Array(own) + others.prefix(Self.open) + others.dropFirst(Self.open).filter { page.second == .pianist($0.id) }
    }

    private var pianists: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !near.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(near) { one in
                            let isOn = page.second == .pianist(one.id)
                            Button { choose(one) } label: {
                                VStack(alignment: .leading, spacing: 2) { Text(one.player).bold(); Text(about(one)).font(.subheadline).foregroundStyle(Color.reading) }
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(isOn ? Color.button : Color.card, in: .rect(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("pianist \(one.player)")
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                }
            }
            // Not at the end of the row: there a finger reaches them only after many swipes.
            HStack(spacing: 14) {
                if all.count > near.count { Button("All \(all.count) recordings", systemImage: "list.bullet") { isChoosing = true } }
                Button("Find on YouTube", systemImage: "magnifyingglass") { find("") }
                if NoteWriter.isThere, page.sheet != nil { Button("Add a recording", systemImage: "plus") { hush(); page.drop(); adds = true } }
            }
            .buttonStyle(.bordered).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func about(_ one: Performance) -> String {
        [one.year.map { "\($0)" }, one.hasNotes ? Duration.seconds(one.seconds).formatted(.time(pattern: .minuteSecond)) : "no notes yet", one.video == nil ? "without video" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    private var everybody: some View {
        NavigationStack {
            PaperList {
                ForEach(all.filter { search.isEmpty || $0.player.localizedStandardContains(search) }) { one in
                    Button { isChoosing = false; choose(one) } label: {
                        HStack { Text(one.player).foregroundStyle(.primary); Spacer(); Text(about(one)).foregroundStyle(.secondary) }.contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .font(.title3)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Pianist")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { isChoosing = false } } }
        }
    }

    private func choose(_ one: Performance) {
        hush()
        if page.performances.contains(one) { page.second = .pianist(one.id) } else if let new = SideBySide(page.tune.first { $0.id == one.ground } ?? one) {
            page = new
            page.second = .pianist(one.id)
            show()
        }
    }

    @ViewBuilder private var watching: some View {
        if let one = page.performance(page.second) {
            if let problem = one.video == nil ? nil : video.problem { Text(problem).foregroundStyle(Color.reading) } else if one.video != nil {
                VideoView(video: video).aspectRatio(16 / 9, contentMode: .fit).frame(maxHeight: 360).clipShape(.rect(cornerRadius: 10)).frame(maxWidth: .infinity)
            }
            HStack(spacing: 14) {
                if one.hasNotes {
                    Button(playing?.who == page.second && playing?.bars == whole ? "Stop" : "Hear \(one.player) from the notes", systemImage: playing?.who == page.second && playing?.bars == whole ? "stop.fill" : "pianokeys") {
                        if playing != nil { hush() } else { play([page.second!], whole) }
                    }
                } else if NoteWriter.isThere, isSeen(one), let entry = page.entry(one) {
                    Button("Write its notes down while it plays", systemImage: "mic") { hush(); page.drop(); writing = entry }
                }
                if let id = one.video, video.problem != nil { Button("Watch it on YouTube's page", systemImage: "play.rectangle") { find(one.player, YouTube.watch(id, at: one.start ?? 0)) } }
                if !isSeen(one) { Button("Look for the video on YouTube", systemImage: "magnifyingglass") { find(one.isNamed == false ? "" : one.player) } }
            }
            .buttonStyle(.bordered).lineLimit(1).minimumScaleFactor(0.7)
            if let entry = page.entry(one) {
                HStack(spacing: 14) {
                    Text(entry.video == nil ? "Added by you" : entry.title).lineLimit(2).foregroundStyle(Color.reading)
                    Spacer()
                    if one.isAdded { Button("Who plays", systemImage: "pencil") { (name, naming) = (one.player, entry) } }
                    Button("Take out", systemImage: "trash", role: .destructive) { leaving = one.id }
                        .confirmationDialog("Take out “\(one.player)”?", isPresented: Binding { leaving == one.id } set: { if !$0 { leaving = nil } }, titleVisibility: .visible) { Button("Take out", role: .destructive) { takeOut(entry) } } message: { Text(entry.hasNotes ? "The app keeps no other copy of its notes." : one.hasNotes ? "It stays among the other recordings." : "It can be found on YouTube again.") }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func takeOut(_ entry: Recordings.Own) {
        leaving = nil
        hush()
        let isGround = page.sheet == nil && page.performances.first?.id == entry.id
        Recordings.shared.delete(entry.id)
        // A page whose notes were these goes on with another recording of the tune.
        if !isGround { page.reload(); show() } else if let other = page.tune.first(where: { $0.id != entry.id && $0.hasNotes }), let new = SideBySide(other) { page = new; show() } else { dismiss() }
    }

    /// YouTube's page of results for the piece, with a pianist's name before it where one is looked for.
    private func find(_ player: String, _ address: URL? = nil) {
        hush()
        page.drop()
        added = nil
        let piece = ScoreWords(title: title, composer: page.composer).ways.first ?? title
        finding = Finding(words: "\(player) \(piece) piano".trimmingCharacters(in: .whitespaces), opens: address)
    }
    /// The page is as it was left: whom the user added last comes first.
    private func found() {
        page.reload()
        if let added, let entry = Recordings.shared.of(page.place).first(where: { $0.id == added }) { show(entry) } else { show() }
    }
    private func show(_ entry: Recordings.Own) {
        page.reload()
        if let one = page.performance(of: entry) { choose(one) }
        show()
    }

    /// How far the places can be trusted where one of the two is a recording; the user's own playings are exact.
    /// Beside another playing, 93 of 100 places are right by the exact keys: measured on 54 recordings that were written down by the collection's program.
    /// The app's own writing down errs less, in 1 place of 100 on 15 clean recordings; how much in a room with noise is not measured.
    private var exactness: String? {
        let recordings = [page.first, page.second].compactMap { page.performance($0) }
        if recordings.isEmpty { return nil }
        return recordings.allSatisfy(\.isAdded) ? "The app wrote down the notes of the recording: a few places can be its mistake. Your ears decide." : "A program wrote down the notes of the recording: about 1 place in 14 is its mistake. Your ears decide."
    }

    /// Its video can be watched here.
    private func isSeen(_ one: Performance?) -> Bool { one?.video != nil && video.problem == nil }

    private var whole: Range<Int> { page.second.flatMap { page.takes[$0] }?.bars(page.ground) ?? 0..<page.ground.begins.count - 1 }

    private func show() { if let one = page.performance(page.second), let id = one.video { video.show(id, at: one.start ?? 0) } }

    // MARK: What comes next

    private var advice: String {
        if page.count > 0 { return "Playing: \(page.count) notes. It is compared \(Int(SideBySide.rest)) seconds after the last one." }
        if page.isLost { return "These notes are not found in the piece. Play at least one or two bars of it." }
        if page.performances.isEmpty { return "Choose on YouTube who you want to hear, one pianist or several. They stay at this piece." }
        if let one = page.performance(page.second), !one.hasNotes, let own = ownAdvice(one) { return own }
        switch page.step {
        case .playFirst: return "Play the piece or a passage in your own way first, before you hear anybody.\(onFewKeys)"
        case .hear(let name): return "\(isSeen(page.performance(page.second)) ? "Watch" : "Hear") \(name) now. Listen for one thing at a time: first the loudness, then where the time goes."
        case .imitate(let name): return "Play the same passage as \(name) does. It is compared by itself when you stop.\(onFewKeys)"
        case .look: return page.differences.isEmpty ? "No place differs clearly. The lines show the small differences." : "The largest differences stand first. Each playing is measured against the rest of itself: “louder here” is not louder in all. Hear both, and play again if you like.\(page.heard.count > 1 ? " When you have heard enough, play it in your own way again." : "")"
        case .ownWay: return "Now play it in your own way again, with nobody in the ear."
        }
    }

    private var onFewKeys: String { settings.room.isWhole ? "" : " One hand is enough, in any octave." }

    /// Beside a video without notes the ears compare.
    private func ownAdvice(_ one: Performance) -> String? {
        if page.sheet == nil { return "Watch \(one.player). Once its notes are written down, you learn a passage from them, and your playing is laid beside it." }
        return switch page.step {
        case .playFirst, .hear, .ownWay: nil
        case .imitate: "Play the same passage as \(one.player) does. Then hear yourself, and watch \(one.player) once more."
        case .look: "Hear yourself, and watch \(one.player) once more. With its notes written down, the app shows where you differ."
        }
    }

    private var forward: some View {
        HStack(spacing: 14) {
            if let one = page.following { Button("Next: \(one.player)", systemImage: "arrow.right") { choose(one) }.buttonStyle(.main) }
            if let tune = page.nextTune() { Button("Next piece: \(TuneNames.shared.title(tune))", systemImage: "arrow.right") { hush(); if let new = SideBySide(tune) { page = new; show() } }.buttonStyle(.bordered) }
            if let id = Performances.shared.next(after: page.id.hasPrefix("repertoire-") ? String(page.id.dropFirst("repertoire-".count)) : page.id), let (entry, shelf) = Performances.score(id) {
                if page.following == nil { Button("Next piece: \(entry.title)", systemImage: "arrow.right") { go(entry, shelf) }.buttonStyle(.main) } else { Button("Next piece: \(entry.title)") { go(entry, shelf) }.buttonStyle(.bordered) }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func go(_ entry: Pieces.Shelf.Entry, _ shelf: Pieces.Shelf) {
        hush()
        do { next = try Pieces.shared.open(entry, of: shelf).id } catch { log.error("piece not opened: \(error, privacy: .public)") }
    }

    // MARK: Side by side

    @ViewBuilder private var comparison: some View {
        HStack(spacing: 12) {
            choice($page.first, Self.firstColor)
            Text("and")
            choice($page.second, Self.secondColor)
            Spacer()
            Text(page.name(page.bars).capitalizedFirst).foregroundStyle(Color.reading)
        }
        .font(.title3)
        if let a = page.first.flatMap({ page.takes[$0] }), let b = page.second.flatMap({ page.takes[$0] }) {
            Strips(a: a.shape, b: b.shape, ground: page.ground, bars: page.bars, differences: page.differences, chosen: passage) { bar in pick(bar) }
            if !page.differences.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(places) { one in
                        Button { chosen = one; passage = one.bars } label: {
                            HStack { Text(page.name(one.bars).capitalizedFirst).bold().frame(width: 150, alignment: .leading); Text(one.text(page.title(page.first), page.title(page.second))); Spacer() }
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(chosen == one ? Color.button : Color.card, in: .rect(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("place \(one.id)")
                    }
                    if places.count < page.differences.count { Button("All \(page.differences.count) places") { isWhole = true }.buttonStyle(.bordered) }
                    if let exactness { Text(exactness).font(.callout).foregroundStyle(Color.reading) }
                }
            }
            if page.silent > 0 { Text("In \(page.silent) of \(counted(page.bars.count, page.sheet == nil ? "part" : "bar")) too few notes were found: nothing is said about them.").font(.callout).foregroundStyle(Color.reading) }
            if let passage { listening(passage) }
        } else if page.performance(page.second)?.hasNotes == false { listening(page.bars) }
        if let plate { sheet(plate) }
    }

    /// The largest ones, and one that was tapped in the lines or in the sheet.
    private var places: [Difference] { isWhole ? page.differences : page.differences.prefix(Self.open) + page.differences.dropFirst(Self.open).filter { $0 == chosen } }

    private func choice(_ who: Binding<SideBySide.Who?>, _ color: Color) -> some View {
        Menu {
            ForEach(page.own, id: \.self) { date in Button("You, \(date.formatted(date: .abbreviated, time: .shortened))") { hush(); who.wrappedValue = .own(date) } }
            ForEach(page.performances.filter { near.contains($0) || who.wrappedValue == .pianist($0.id) }) { one in Button(one.player) { hush(); who.wrappedValue = .pianist(one.id) } }
        } label: {
            HStack(spacing: 8) { Circle().fill(color).frame(width: 14, height: 14); Text(page.title(who.wrappedValue)).bold(); Image(systemName: "chevron.down").font(.footnote) }
        }
        .buttonStyle(.plain)
    }

    private func listening(_ bars: Range<Int>) -> some View {
        HStack(spacing: 14) {
            Text(page.name(bars).capitalizedFirst).bold()
            if let a = page.first { Button(page.title(a), systemImage: "speaker.wave.2.fill") { play([a], bars) }.accessibilityIdentifier("hear first") }
            if let b = page.second, page.takes[b] != nil { Button(page.title(b), systemImage: "speaker.wave.2.fill") { play([b], bars) }.accessibilityIdentifier("hear second") }
            if let a = page.first, let b = page.second, page.takes[b] != nil { Button("One after the other", systemImage: "arrow.left.arrow.right") { play([b, a], bars) } }
            if let one = page.performance(page.second), isSeen(one), let take = page.takes[page.second!] {
                Button("In the video", systemImage: "play.rectangle") {
                    hush(); page.began(page.second)
                    let own = take.passage(bars, page.ground), start = one.start ?? 0
                    video.play(from: start + own.from, to: start + own.to)
                }
            } else if let one = page.performance(page.second), isSeen(one), !one.hasNotes {
                Button(one.player, systemImage: "play.rectangle") { hush(); video.play(from: one.start ?? 0) }
            }
            if playing != nil || video.isPlaying { Button("Stop", systemImage: "stop.fill") { hush() } }
        }
        .buttonStyle(.bordered).lineLimit(1).minimumScaleFactor(0.6)
    }

    private func sheet(_ plate: Plate) -> some View {
        LazyVStack(spacing: 16) {
            ForEach(plate.engraving.lines.indices.filter { plate.engraving.lines[$0].overlaps(passage ?? page.bars) }, id: \.self) { number in
                SheetLine(plate: plate, number: number, tint: { bar in passage?.contains(bar) == true ? Color.button.opacity(0.45) : page.differences.contains { $0.bars.contains(bar) } ? Color.card : nil }, position: playing == nil ? nil : { position($0, plate) }, tap: { _, bar in pick(bar) })
            }
        }
    }

    private func pick(_ bar: Int) {
        guard page.bars.contains(bar) else { return }
        chosen = page.differences.first { $0.bars.contains(bar) }
        passage = chosen?.bars ?? bar..<bar + 1
    }

    // MARK: Sound

    /// The same piano for all, so that only the playing differs.
    private func play(_ all: [SideBySide.Who], _ bars: Range<Int>) {
        hush()
        page.drop()
        Task {
            for who in all {
                guard let take = page.takes[who] else { continue }
                let own = take.passage(bars, page.ground), pace = Double(tempo) / 100
                do {
                    let strokes = own.strokes.map { Sheet.Sounding(key: $0.key, on: $0.on / pace, off: $0.off / pace, velocity: $0.velocity) }
                    let start = try player.perform(strokes), until = start + (own.to - own.from) / pace + 0.6
                    page.began(who)
                    playing = Playing(who: who, start: start + 0.08 / pace, from: own.from, until: until, bars: bars, pace: pace)
                    let mine = playing
                    try? await Task.sleep(for: .seconds(until - SightReader.now))
                    guard playing == mine || playing == nil else { return }
                } catch { log.error("not played: \(error, privacy: .public)"); return }
            }
            playing = nil
        }
    }
    private func hush() {
        if playing != nil { playing = nil; player.stop() }
        video.pause()
    }

    /// Where in the score the one that sounds is.
    private func position(_ date: Date, _ plate: Plate) -> Double? {
        guard let playing, let take = page.takes[playing.who] else { return nil }
        let place = take.laid.place(at: playing.from + (SightReader.now - playing.start) * playing.pace) * 480
        return place >= 0 && place < Double(plate.begins.last!) ? place : nil
    }
}

/// Two lines over the bars, one above the other for time and for loudness; up is faster and louder. Without numbers: the middle of each is its own.
private struct Strips: View {
    let a: Shaping, b: Shaping, ground: Ground, bars: Range<Int>, differences: [Difference], chosen: Range<Int>?
    let tap: (Int) -> Void

    private var beats: [Int] { ground.bars.indices.filter { bars.contains(ground.bars[$0]) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            strip(.tempo, "Time", "moves on", "takes time", 1.0)
            strip(.loudness, "Loudness", "louder", "softer", 36)
        }
    }

    private func strip(_ side: Shaping.Side, _ name: String, _ up: String, _ down: String, _ span: Double) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading) { Text(up); Spacer(); Text(name).bold().foregroundStyle(.primary); Spacer(); Text(down) }
                .font(.subheadline).foregroundStyle(Color.reading).frame(width: 84, height: 120, alignment: .leading)
            GeometryReader { space in
                let own = beats, width = space.size.width / Double(max(1, bars.count))
                Canvas { context, size in
                    for one in differences where one.side == side {
                        let part = one.bars.clamped(to: bars)
                        context.fill(Path(CGRect(x: Double(part.lowerBound - bars.lowerBound) * width, y: 0, width: Double(part.count) * width, height: size.height)), with: .color(Color.card))
                    }
                    if let chosen = chosen?.clamped(to: bars), !chosen.isEmpty {
                        context.stroke(Path(roundedRect: CGRect(x: Double(chosen.lowerBound - bars.lowerBound) * width + 1, y: 1, width: Double(chosen.count) * width - 2, height: size.height - 2), cornerRadius: 6), with: .color(Color.button), lineWidth: 2)
                    }
                    context.stroke(Path { $0.move(to: CGPoint(x: 0, y: size.height / 2)); $0.addLine(to: CGPoint(x: size.width, y: size.height / 2)) }, with: .color(Color.track), lineWidth: 1)
                    for (shape, color) in [(b, SideBySideView.secondColor), (a, SideBySideView.firstColor)] {
                        var path = Path(), isDown = false
                        for beat in own {
                            guard let value = smooth(shape, side, beat) else { isDown = false; continue }
                            let bar = ground.bars[beat], all = ground.begins[bar + 1] - ground.begins[bar], x = (Double(bar - bars.lowerBound) + ((ground.beats[beat] + ground.beats[beat + 1]) / 2 - ground.begins[bar]) / max(0.01, all)) * width
                            let point = CGPoint(x: x, y: size.height * (0.5 - max(-0.5, min(0.5, value / span)) * 0.94))
                            if isDown { path.addLine(to: point) } else { path.move(to: point); isDown = true }
                        }
                        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                }
                .contentShape(.rect)
                .onTapGesture { tap(bars.lowerBound + min(bars.count - 1, max(0, Int($0.x / width)))) }
            }
            .frame(height: 120)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) of both over the bars")
    }

    /// Over three beats, so that the line shows the shaping and not every note.
    private func smooth(_ shape: Shaping, _ side: Shaping.Side, _ beat: Int) -> Double? {
        guard shape.off(side, beat) != nil else { return nil }
        let near = (max(0, beat - 1)...min(ground.bars.count - 1, beat + 1)).compactMap { shape.off(side, $0) }
        return near.reduce(0, +) / Double(near.count)
    }
}
