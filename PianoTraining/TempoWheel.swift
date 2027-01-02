import SwiftUI
#if !RULES
import UIKit
#endif

/// "tempo selection should be a discrete horizontal spinner everywhere with +10 -10 buttons to either side and anything else like this where you increment or decrement something over a large range of numbers":
/// the numbers on which it stops, and how far its buttons go. "there should be +/-20 and 40 buttons as well".
struct Stops: Equatable {
    let range: ClosedRange<Int>, all: [Int]
    /// 10; where the number goes by fifties or hundreds 100 or 200, and where by twenties 40: the notes of ten beats in sixteenths.
    let jump: Int
    /// How many of these jumps each button goes, on either side: one, two and four. Of other numbers than a tempo only where there is room for two presses of it.
    let ways: [Int]
    private static func ways(_ range: ClosedRange<Int>, _ jump: Int, isTempo: Bool) -> [Int] { [1, 2, 4].filter { isTempo || $0 == 1 || (range.upperBound - range.lowerBound) / jump >= 2 * $0 } }

    /// From so many stops on a range is a large one. Fewer are gone through with the plus and minus.
    static let many = 25
    static func areMany(_ range: ClosedRange<Int>, _ step: Int) -> Bool { (range.upperBound - range.lowerBound) / one(step) >= many }
    /// By fives and tens it went only to be quicker. Other steps have their meaning, as eight bars or a quarter of one: these stay.
    private static func one(_ step: Int) -> Int { [5: 1, 10: 1, 20: 4, 50: 10, 100: 20][step] ?? step }

    /// `step`: how far a plus went. The ends are always among them; where there is none, the wheel has the first two thousand.
    init(_ range: ClosedRange<Int>, step: Int = 1, isTempo: Bool = false) {
        let by = Self.one(step), last = range.lowerBound + min(range.upperBound - range.lowerBound, 2000 * by)
        let whole = stride(from: range.lowerBound / by * by, through: last, by: by).filter { $0 > range.lowerBound && $0 < last }
        (self.range, jump, all, ways) = (range, 10 * by, [range.lowerBound] + whole + (last > range.lowerBound ? [last] : []), Self.ways(range, 10 * by, isTempo: isTempo))
    }
    /// Before the first number one stop that stands for none, ten before it.
    init(noneOr numbers: ClosedRange<Int>) {
        (range, jump, all) = (numbers.lowerBound - 10...numbers.upperBound, 10, [numbers.lowerBound - 10] + numbers)
        ways = Self.ways(range, jump, isTempo: false)
    }
    /// Every number up to a hundred, above it each tenth one.
    init(upTo most: Int) {
        (range, jump) = (1...max(1, most), 10)
        all = Array(1...max(1, min(100, most))) + (most > 100 ? stride(from: 110, to: most, by: 10) + [most] : [])
        ways = Self.ways(range, jump, isTempo: false)
    }

    /// Where the wheel stands: at the nearest one, for a number outside at the end.
    func place(of value: Int) -> Int {
        guard let next = all.firstIndex(where: { $0 >= value }) else { return all.count - 1 }
        return next > 0 && value - all[next - 1] < all[next] - value ? next - 1 : next
    }
    /// With a button on the left (-1, -2 or -4) or on the right (1, 2 or 4): to the end at most, and none from there.
    func jumped(_ value: Int, _ way: Int) -> Int? {
        guard way > 0 ? value < range.upperBound : value > range.lowerBound else { return nil }
        return min(range.upperBound, max(range.lowerBound, min(range.upperBound, max(range.lowerBound, value)) + way * jump))
    }
    /// The next place for VoiceOver, or the one before; none beyond the ends and while it is off.
    func beside(_ place: Int, _ way: Int, isOn: Bool) -> Int? { isOn && all.indices.contains(place + way) ? place + way : nil }
}

/// The wheel of the numbers between its buttons: -40, -20 and -10 on the left, +10, +20 and +40 on the right.
struct Spinner: View {
    let name: String, stops: Stops
    @Binding var value: Int
    /// By how much the number changes with the nearest button, and what stands on the wheel and, for VoiceOver, for the number that is set.
    private let one: Double
    let label: (Int) -> String, text: (Int) -> String
    @ScaledMetric(relativeTo: .title3) private var width: CGFloat = 44
    /// Two of its numbers, or nothing would tell that it turns.
    @ScaledMetric(relativeTo: .title3) private var least: CGFloat = 72
    #if !RULES
    @State private var turning = Turning()
    #endif

    /// On the wheel stands the number as the page writes it, or the name where it has one, as a key.
    init(_ name: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int = 1, isTempo: Bool = false, text: @escaping (Int) -> String) { self.init(name, value, Stops(range, step: step, isTempo: isTempo), text: text) }
    init(_ name: String, _ value: Binding<Int>, _ stops: Stops, text: @escaping (Int) -> String) {
        let typing = Typing(range: stops.range, text: text), last = stops.all.last!, hasNumber = typing.isThere
        // By how much the number on the page changes, which may be a tenth of the one that is kept.
        self.init(name, value, stops, by: hasNumber && stops.range.contains(last - stops.jump) ? typing.shown(last) - typing.shown(last - stops.jump) : Double(stops.jump), label: { value in
            // What stands for none has no number, as "as it goes" before 20.
            if value > 1, value == stops.range.lowerBound, Typing.numbers(text(value)).isEmpty { return "–" }
            return hasNumber ? Self.said(typing.shown(value)) : text(value)
        }, text: text)
    }
    init(_ name: String, _ value: Binding<Int>, _ stops: Stops, by one: Double, label: @escaping (Int) -> String, text: @escaping (Int) -> String) {
        (self.name, _value, self.stops, self.one, self.label, self.text) = (name, value, stops, one, label, text)
    }
    private static func said(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) }
    /// How wide it is beside something else.
    var usual: CGFloat { stops.ways.count > 1 ? 420 : 310 }
    /// What stands on a button.
    func by(_ way: Int) -> String { (way < 0 ? "−" : "+") + Self.said(one * Double(abs(way))) }

    #if !RULES
    var body: some View {
        if stops.ways.count == 1 { line(stops.ways) } else {
            ViewThatFits(in: .horizontal) {
                line(stops.ways)
                // In a narrow window and with large letters the far ones stand below.
                VStack(spacing: 6) {
                    line([1])
                    HStack(spacing: 4) { buttons(stops.ways.dropFirst().reversed().map { -$0 }); Spacer(minLength: 0); buttons(Array(stops.ways.dropFirst())) }
                }
            }
        }
    }
    private func line(_ ways: [Int]) -> some View {
        HStack(spacing: 4) {
            buttons(ways.reversed().map { -$0 })
            Wheel(value: $value, stops: stops, name: name, label: label, text: text, turning: turning).frame(minWidth: least, idealWidth: least, maxWidth: .infinity)
            buttons(ways)
        }
    }
    private func buttons(_ ways: [Int]) -> some View { ForEach(ways, id: \.self, content: button) }

    private func button(_ way: Int) -> some View {
        Button { press(way) } label: {
            Text(by(way)).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).fixedSize().padding(.horizontal, 4).frame(minWidth: width, minHeight: 44)
                .background(Color.button, in: .rect(cornerRadius: 10)).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(stops.jumped(value, way) == nil).accessibilityLabel("\(name), \(by(abs(way)).dropFirst()) \(way < 0 ? "less" : "more")")
    }
    /// From the number as it is now, which may be another one than when the page was drawn; while the wheel still turns, from the one in its middle. It stands there at once.
    private func press(_ way: Int) {
        guard let next = stops.jumped(turning.passing ?? value, way) else { return }
        turning.stand(at: next)
        value = next
    }
    #endif
}

#if !RULES
/// A spinner beside other words: as wide as its buttons and numbers are with the text size of the page. `least`: the width of one with a single button on each side.
struct SizedSpinner: View {
    let spinner: Spinner
    var least: CGFloat?
    @ScaledMetric(relativeTo: .title3) private var scale: CGFloat = 1
    var body: some View { spinner.frame(width: scale * (spinner.stops.ways.count > 1 ? spinner.usual : least ?? spinner.usual)) }
}

/// A row with a spinner: beside the name and its explanation, or under them where that is too narrow. The number above it can be typed.
struct Spun: View {
    let words: Words, typed: TypedNumber, spinner: Spinner
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .title3) private var least: CGFloat = 250
    @ScaledMetric(relativeTo: .title3) private var scale: CGFloat = 1

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                Named(words, stacked: true).frame(minWidth: least, idealWidth: least, maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 4) { typed.spoken; spinner }.frame(width: scale * spinner.usual)
            }
            VStack(alignment: .leading, spacing: 6) {
                // With large text a word of the name would break beside the number.
                if type.isAccessibilitySize { Text(words.name); typed.spoken } else { HStack(alignment: .firstTextBaseline) { Text(words.name); Spacer(minLength: 12); typed.spoken } }
                Explanation(about: words.about)
                spinner
            }
        }
    }
}
#endif

/// A tempo: a few usual ones to tap, and under them the spinner over the whole line.
struct Tempo: Row {
    @Environment(\.isTight) private var isTight
    let words: Words
    @Binding var value: Int
    let range: ClosedRange<Int>
    let text: (Int) -> String

    nonisolated static let usual = [30, 60, 90, 120, 160, 200]
    /// Those to tap that can be set here.
    func offered(_ tempos: [Int] = usual) -> [Int] { tempos.filter(range.contains) }

    init(_ words: Words, usual: Int?, _ value: Binding<Int>, _ range: ClosedRange<Int>, text: @escaping (Int) -> String) {
        (self.words, _value, self.range, self.text) = (words.usual(usual.map(text)), value, range, text)
    }
    init(_ name: String, _ about: String?, usual: Int?, _ value: Binding<Int>, _ range: ClosedRange<Int>, text: @escaping (Int) -> String) {
        self.init(Words(name, about), usual: usual, value, range, text: text)
    }

    var typed: TypedNumber { TypedNumber(words.name, $value, range, text) }

    #if !RULES
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            (isTight ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))) {
                Text(words.name)
                typed.spoken.foregroundStyle(.secondary).monospacedDigit().multilineTextAlignment(isTight ? .leading : .trailing).frame(maxWidth: .infinity, alignment: isTight ? .leading : .trailing)
            }
            Explanation(about: words.about)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { presets(Self.usual) }
                // Large text: in two lines.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) { presets(Array(Self.usual.prefix(3))) }
                    HStack(spacing: 8) { presets(Array(Self.usual.suffix(3))) }
                }
            }
            Spinner(words.name, $value, range, isTempo: true, text: text)
        }
    }
    #endif

    private func presets(_ tempos: [Int]) -> some View {
        ForEach(offered(tempos), id: \.self) { tempo in
            Button { value = tempo } label: { Text("\(tempo)").monospacedDigit().lineLimit(1).fixedSize().frame(minWidth: 34) }
                .buttonStyle(.bordered).accessibilityLabel("\(tempo), \(words.name)")
        }
    }
}

#if !RULES
/// What the buttons know of the wheel between them.
@MainActor private final class Turning {
    /// One for each arrangement that was tried for its width: the one that is on the page counts.
    let sides = NSHashTable<Wheel.Side>.weakObjects()
    private var shown: (side: Wheel.Side, keeper: Wheel.Keeper)? { sides.allObjects.first { $0.window != nil }.flatMap { side in (side.picker.delegate as? Wheel.Keeper).map { (side, $0) } } }

    /// The number in the middle while it turns; none while it stands.
    var passing: Int? {
        guard let (side, keeper) = shown else { return nil }
        let middle = CGPoint(x: side.picker.bounds.midX, y: side.picker.bounds.midY)
        func off(_ row: Int) -> CGFloat? { side.picker.view(forRow: row, forComponent: 0).map { abs($0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: side.picker).y - middle.y) } }
        let near = keeper.wheel.stops.all.indices.compactMap { row in off(row).map { (row, $0) } }.min { $0.1 < $1.1 }
        return near.flatMap { $0.0 == keeper.stands ? nil : keeper.wheel.stops.all[$0.0] }
    }
    func stand(at value: Int) {
        guard let (side, keeper) = shown else { return }
        keeper.stands = keeper.wheel.stops.place(of: value)
        side.picker.selectRow(keeper.stands, inComponent: 0, animated: false)
    }
}

/// `UIPickerView` turned by a quarter: momentum, settling and ticks are those of the Clock app. The greater numbers are on the right.
private struct Wheel: UIViewRepresentable {
    @Binding var value: Int
    let stops: Stops, name: String, label: (Int) -> String, text: (Int) -> String, turning: Turning
    @ScaledMetric(relativeTo: .title3) private var scale: CGFloat = 1
    /// From one number to the next, and how high the line is. More than three digits need more room.
    private var spacing: CGFloat { scale * (46 + 11 * CGFloat(max(0, [stops.all.first!, stops.all[stops.all.count / 2], stops.all.last!].map { label($0).count }.max()! - 3))) }
    private var height: CGFloat { scale * 40 }

    func makeCoordinator() -> Keeper { Keeper(self) }

    func makeUIView(context: Context) -> Side {
        let side = Side()
        (side.picker.dataSource, side.picker.delegate) = (context.coordinator, context.coordinator)
        side.turn = { [keeper = context.coordinator] in keeper.turn(side.picker, by: $0) }
        side.picker.selectRow(context.coordinator.stands, inComponent: 0, animated: false)
        turning.sides.add(side)
        return side
    }

    func updateUIView(_ side: Side, context: Context) {
        let keeper = context.coordinator, before = keeper.wheel
        keeper.wheel = self
        (side.accessibilityLabel, side.accessibilityValue) = (name, text(value))
        side.picker.isUserInteractionEnabled = context.environment.isEnabled
        side.alpha = context.environment.isEnabled ? 1 : 0.4
        side.accessibilityTraits = context.environment.isEnabled ? .adjustable : [.adjustable, .notEnabled]
        let isOther = before.stops != stops || before.spacing != spacing
        if isOther { side.picker.reloadAllComponents() }
        // Only what was set elsewhere moves it: a wheel that is turning is left alone.
        let wanted = stops.place(of: value)
        guard isOther || wanted != keeper.stands else { return }
        keeper.stands = wanted
        // At once: each change would begin the movement anew, and while they follow quickly nothing would be seen to move.
        side.picker.selectRow(wanted, inComponent: 0, animated: false)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Side, context: Context) -> CGSize? {
        CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 72 * scale, height: height)
    }

    /// VoiceOver has it as one thing to turn, at the place of its row: a picker that is turned tells a place that is as long as the picker is wide, counted from the window's edge and not the screen's.
    final class Side: UIView {
        let picker = UIPickerView()
        /// To the next number, or the one before.
        var turn: (Int) -> Void = { _ in }
        /// What the picker keeps free on both sides of its rows.
        private let margin: CGFloat = 9

        init() {
            super.init(frame: .zero)
            clipsToBounds = true
            isAccessibilityElement = true
            picker.transform = CGAffineTransform(rotationAngle: -.pi / 2)
            addSubview(picker)
        }
        required init?(coder: NSCoder) { nil }

        override func accessibilityIncrement() { turn(1) }
        override func accessibilityDecrement() { turn(-1) }

        override func layoutSubviews() {
            super.layoutSubviews()
            picker.bounds = CGRect(x: 0, y: 0, width: bounds.height + 2 * margin, height: bounds.width)
            picker.center = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }

    /// A number on the wheel, upright again.
    private final class Digits: UIView {
        let label = UILabel()

        init() {
            super.init(frame: .zero)
            label.textAlignment = .center
            label.transform = CGAffineTransform(rotationAngle: .pi / 2)
            addSubview(label)
        }
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            label.bounds = CGRect(x: 0, y: 0, width: bounds.height, height: bounds.width)
            label.center = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }

    final class Keeper: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
        var wheel: Wheel
        /// The place of the number that the wheel stands on, or turns to.
        var stands: Int

        init(_ wheel: Wheel) { (self.wheel, stands) = (wheel, wheel.stops.place(of: wheel.value)) }

        func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
        func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { wheel.stops.all.count }
        func pickerView(_ pickerView: UIPickerView, rowHeightForComponent component: Int) -> CGFloat { wheel.spacing }
        func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int) -> CGFloat { wheel.height }
        func pickerView(_ pickerView: UIPickerView, viewForRow row: Int, forComponent component: Int, reusing view: UIView?) -> UIView {
            let digits = view as? Digits ?? Digits()
            digits.label.text = wheel.label(wheel.stops.all[row])
            // By the text size of its window, as the words around it, which may be another one than the iPad's.
            digits.label.font = UIFontMetrics(forTextStyle: .title3).scaledFont(for: .monospacedDigitSystemFont(ofSize: 20, weight: .regular), compatibleWith: pickerView.traitCollection)
            return digits
        }
        func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
            stands = row
            wheel.value = wheel.stops.all[row]
        }

        func turn(_ picker: UIPickerView, by step: Int) {
            guard let next = wheel.stops.beside(stands, step, isOn: picker.isUserInteractionEnabled) else { return }
            (stands, wheel.value) = (next, wheel.stops.all[next])
            picker.selectRow(next, inComponent: 0, animated: false)
        }
    }
}
#endif
