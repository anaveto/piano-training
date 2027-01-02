import SwiftUI

/// The buttons that show and hide the charts of free play. While one is open the key stands beside them, for which they are.
struct ChartButtons: View {
    @Binding var charts: FreeCharts

    var body: some View {
        Flow(gap: 8) {
            ForEach(FreeCharts.Chart.allCases, id: \.self) { chart in
                let isOpen = charts.open.contains(chart)
                Button { charts.turn(chart) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isOpen ? "checkmark.circle.fill" : "circle").imageScale(.small)
                        Text(chart.rawValue)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 44).background(isOpen ? Color.button : .track.opacity(0.5), in: .capsule).contentShape(.capsule)
                }
                .accessibilityLabel(chart.rawValue).accessibilityAddTraits(isOpen ? .isSelected : [])
            }
            if !charts.open.isEmpty {
                Menu {
                    ForEach([false, true], id: \.self) { isMinor in
                        Menu(isMinor ? "Minor" : "Major") {
                            ForEach(Fifths.Field.all.filter { $0.isMinor == isMinor }.flatMap(\.keys), id: \.self) { key in Button(key.full) { charts.choose(key) } }
                        }
                    }
                } label: { ChartChoice(words: "Key: \(charts.key.full)") }
            }
        }
        .font(.headline).foregroundStyle(Color.primary).buttonStyle(.plain)
    }
}

/// What a menu of the charts is set to.
private struct ChartChoice: View {
    let words: String
    var body: some View {
        HStack(spacing: 6) {
            Text(words)
            Image(systemName: "chevron.up.chevron.down").imageScale(.small)
        }
        .font(.headline).foregroundStyle(Color.primary).padding(.horizontal, 14).frame(minHeight: 44).overlay(Capsule().stroke(Color.aside, lineWidth: 1.5)).contentShape(.capsule)
        .accessibilityElement().accessibilityLabel(words)
    }
}

/// The open charts, in as many columns as have room. What is played has another colour in each of them.
struct ChartsView: View {
    @Binding var charts: FreeCharts
    let shown: [Int]
    let chord: Chord?

    var body: some View {
        GeometryReader { area in
            let all = charts.shown, columns = max(1, min(all.count, Int(area.size.width / 380)))
            ScrollView {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(0..<columns, id: \.self) { column in
                        VStack(spacing: 16) {
                            ForEach(stride(from: column, to: all.count, by: columns).map { all[$0] }, id: \.self) { chart in
                                // Alone it fills the page; of several the next one shows its upper edge.
                                VStack(spacing: 8) { view(chart, max(320, area.size.height - (all.count > 1 ? 90 : 24))) }
                                    .frame(maxWidth: .infinity).padding(12).background(Color.card, in: .rect(cornerRadius: 16))
                            }
                        }
                        .frame(maxWidth: 640)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder private func view(_ chart: FreeCharts.Chart, _ height: Double) -> some View {
        switch chart {
        case .fifths: CircleChart(key: charts.key, played: FreeCharts.field(chord)) { charts.tap($0) }.frame(maxHeight: height)
        case .chords: ChordsChart(charts: charts, chord: chord)
        case .scale: ScaleChart(charts: $charts, shown: shown)
        case .shapes: ShapesChart(charts: $charts, chord: chord, shown: shown)
        case .intervals: IntervalsChart(charts: charts, shown: shown)
        }
    }
}

/// What is to be known of a chart, below it.
private struct ChartWords: View {
    let words: String
    var body: some View { Text(words).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
}

/// A cell of a chart: lit while it is played.
private struct ChartCell<Content: View>: View {
    let isPlayed: Bool, words: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 2) { content }
            .multilineTextAlignment(.center).padding(6).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isPlayed ? Color.play : .paper, in: .rect(cornerRadius: 10))
            .accessibilityElement().accessibilityLabel(words).accessibilityAddTraits(isPlayed ? .isSelected : [])
    }
}

/// The circle of fifths with all its names: major keys outside, minor ones inside, their signatures around it. A tap chooses the key.
struct CircleChart: View {
    let key: MusicKey
    let played: Fifths.Field?
    let tap: (Fifths.Field) -> Void

    private var words: String { "\(key.full) chosen" + (played.map { ", played: \($0.full)" } ?? "") }

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { area in
                let side = min(area.size.width, area.size.height), radius = FreeCharts.radius * side, middle = CGPoint(x: area.size.width / 2, y: area.size.height / 2)
                ZStack {
                    SignatureRing(side: side).equatable().frame(width: side, height: side).position(middle)
                    Canvas { context, _ in draw(context, middle, radius) }.accessibilityElement().accessibilityLabel("Circle of fifths").accessibilityValue(words)
                    FifthsView.centre(key.sharps, radius).position(middle)
                    ForEach(Fifths.Field.all, id: \.self) { field in
                        let path = FifthsView.shape(field, middle, radius), box = path.boundingRect
                        Button { tap(field) } label: { Color.clear.frame(width: box.width, height: box.height).contentShape(path.offsetBy(dx: -box.minX, dy: -box.minY)) }
                            .buttonStyle(.plain).accessibilityLabel(field.full).accessibilityAddTraits(field.keys.contains(key) ? .isSelected : []).position(x: box.midX, y: box.midY)
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            ChartWords(words: FreeCharts.circleWords)
        }
    }

    private func draw(_ context: GraphicsContext, _ middle: CGPoint, _ radius: Double) {
        let near = FreeCharts.near(key), own = Fifths.Field(key)
        for field in Fifths.Field.all {
            let path = FifthsView.shape(field, middle, radius)
            context.fill(path, with: .color(field == played ? .play : near.contains(field) ? .way : .paper))
            context.stroke(path, with: .color(Color(hex: 0xB9AF9F)), lineWidth: 1)
            FifthsView.write(field.names, in: field, context, middle, radius)
        }
        context.stroke(FifthsView.shape(own, middle, radius), with: .color(FifthsView.ring), lineWidth: max(3, 0.03 * radius))
    }
}

/// The twelve places with their signatures, drawn once: nothing of it moves with what is played.
private struct SignatureRing: View, Equatable {
    let side: Double
    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { place in
                ForEach(FreeCharts.signatures(place), id: \.sharps) { own in
                    NotationView(moments: [], room: .init(steps: 30...38, count: 1), signature: own.sharps, clef: .treble)
                        .frame(width: FreeCharts.sign.width * side, height: FreeCharts.sign.height * side).position(x: (0.5 + own.x) * side, y: (0.5 + own.y) * side)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The chords on the notes of the key, each with its numeral.
private struct ChordsChart: View {
    let charts: FreeCharts
    let chord: Chord?
    @ScaledMetric private var least = 84.0

    var body: some View {
        Text("Chords of \(charts.key.full)").font(.headline)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: 8)], spacing: 8) {
            ForEach(charts.places, id: \.triad) { place in
                let (triad, seventh) = (place.triad.symbol(in: charts.key), place.seventh.symbol(in: charts.key))
                ChartCell(isPlayed: charts.isPlayed(place, chord), words: "\(place.triad.text), \(triad), \(seventh)") {
                    Text(place.triad.text).font(.headline).foregroundStyle(.secondary)
                    Text(triad).font(.title2.weight(.semibold))
                    Text(seventh).font(.body)
                }
            }
        }
        if charts.key.isMinor { ChartWords(words: FreeCharts.minorWords) }
    }
}

/// A scale on the keys, each note with its number.
private struct ScaleChart: View {
    @Binding var charts: FreeCharts
    let shown: [Int]

    var body: some View {
        let degrees = charts.degrees, low = degrees[0].note.key
        Menu {
            ForEach(Material.Group.allCases.filter { group in FreeCharts.scales.contains { $0.group == group } }, id: \.self) { group in
                Menu(group.rawValue) { ForEach(FreeCharts.scales.filter { $0.group == group }, id: \.id) { own in Button(own.name) { charts.choose(scale: own.id) } } }
            }
        } label: { ChartChoice(words: charts.title) }
        KeysChart(drawn: DrawnKeys(low, low + 12), marks: degrees.map { .init(key: $0.note.key, name: $0.note.name, number: $0.number) } + [.init(key: low + 12, name: degrees[0].note.name, number: "1")],
                  played: Set(shown.map { $0 % 12 }))
            .frame(height: 170)
            .accessibilityElement().accessibilityLabel(charts.title).accessibilityValue(degrees.map { "\($0.number) \($0.note.name)" }.joined(separator: ", "))
        if let down = charts.down { Text("Down: " + down.map(\.note.name).joined(separator: "  ")).font(.body).foregroundStyle(.secondary) }
    }
}

/// The usual kinds of chords from one note.
private struct ShapesChart: View {
    @Binding var charts: FreeCharts
    let chord: Chord?
    let shown: [Int]
    @ScaledMetric private var least = 140.0

    var body: some View {
        Menu {
            ForEach(0..<12, id: \.self) { root in Button(Chord(root: root, type: FreeCharts.kinds[0]).symbol) { charts.choose(root: root) } }
        } label: { ChartChoice(words: "From \(charts.shapes[0].symbol)") }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: 8)], spacing: 8) {
            ForEach(charts.shapes, id: \.id) { shape in
                let names = shape.notes.map(\.name).joined(separator: " "), low = shape.notes[0].key
                ChartCell(isPlayed: charts.isPlayed(shape, chord, shown), words: "\(shape.symbol): \(names)") {
                    Text(shape.symbol).font(.headline)
                    KeysChart(drawn: DrawnKeys(low, max(low + 12, shape.notes.last!.key)), marks: shape.notes.map { .init(key: $0.key, name: "", number: "") }, played: []).frame(height: 56)
                    Text(names).font(.callout)
                }
            }
        }
        Button { charts.turnKinds() } label: { Text(charts.kindsWords).font(.headline).padding(.horizontal, 14).frame(minHeight: 44).overlay(Capsule().stroke(Color.aside, lineWidth: 1.5)).contentShape(.capsule) }
            .foregroundStyle(Color.primary).buttonStyle(.plain)
    }
}

/// How far two keys are apart, and what that is called.
private struct IntervalsChart: View {
    let charts: FreeCharts
    let shown: [Int]
    @ScaledMetric private var least = 140.0

    var body: some View {
        let played = FreeCharts.distance(shown)
        // The line has its place while nothing stands there.
        Text(FreeCharts.words(shown) ?? "Play two keys").font(.headline).foregroundStyle(played == nil ? Color.reading : .primary)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: least), spacing: 8)], spacing: 8) {
            ForEach(FreeCharts.distances, id: \.keys) { own in
                let steps = own.keys == 1 ? "1 half step" : "\(own.keys) half steps", example = charts.example(own), name = own.name + (own.other.map { " (\($0))" } ?? "")
                ChartCell(isPlayed: played?.own == own, words: "\(name): \(steps), \(example)") {
                    Text(own.name).font(.headline)
                    if let other = own.other { Text(other).font(.callout).foregroundStyle(.secondary) }
                    Text(own.keys == 1 ? example : "\(steps), \(example)").font(.callout)
                }
            }
        }
        ChartWords(words: FreeCharts.distanceWords)
    }
}

/// Some keys with marks on them, green on those that are held.
struct KeysChart: View {
    struct Mark: Equatable { let key: Int, name: String, number: String }
    let drawn: DrawnKeys, marks: [Mark]
    /// As half steps above C: in whichever octave they are played.
    let played: Set<Int>

    var body: some View {
        Canvas { context, size in
            func box(_ key: Int) -> CGRect { let own = drawn.box(key); return CGRect(x: own.x * size.width, y: own.y * size.height, width: own.width * size.width, height: own.height * size.height) }
            let whites = drawn.whites, blacks = drawn.keys.filter(Fingers.isBlack), dot = min(0.9 * box(blacks[0]).width, 0.3 * size.height)
            for (keys, isBlack) in [(whites, false), (blacks, true)] {
                for key in keys {
                    let path = Path(roundedRect: box(key).insetBy(dx: 0.5, dy: 0.5), cornerRadius: 3)
                    context.fill(path, with: .color(isBlack ? Color(hex: 0x6B635A) : Color(hex: 0xFFFDF8)))
                    context.stroke(path, with: .color(Color(hex: 0xB9AF9F)), lineWidth: 1)
                }
            }
            for mark in marks {
                let box = box(mark.key), isBlack = Fingers.isBlack(mark.key), y = box.maxY - 0.75 * dot
                context.fill(Path(ellipseIn: CGRect(x: box.midX - dot / 2, y: y - dot / 2, width: dot, height: dot)), with: .color(played.contains(mark.key % 12) ? .play : .button))
                if !mark.name.isEmpty {
                    context.draw(Text(mark.name).font(.system(size: (mark.name.count > 2 ? 0.42 : 0.52) * dot, weight: .semibold)).foregroundStyle(Color.black), at: CGPoint(x: box.midX, y: y))
                    context.draw(Text(mark.number).font(.system(size: 0.5 * dot, weight: .medium)).foregroundStyle(isBlack ? Color.white : .reading), at: CGPoint(x: box.midX, y: y - 0.85 * dot))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
