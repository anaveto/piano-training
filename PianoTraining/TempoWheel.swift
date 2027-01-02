import SwiftUI
#if !RULES
import UIKit
#endif

/// "tempo selection should be a discrete horizontal spinner everywhere with +10 -10 buttons to either side and anything else like this where you increment or decrement something over a large range of numbers":
/// the numbers on which it stops, and how far its buttons go.
struct Stops: Equatable {
    let range: ClosedRange<Int>, all: [Int]
    /// 10; where the number goes by fifties or hundreds 100 or 200, and where by twenties 40: the notes of ten beats in sixteenths.
    let jump: Int

    /// From so many stops on a range is a large one. Fewer are gone through with the plus and minus.
    static let many = 25
    static func areMany(_ range: ClosedRange<Int>, _ step: Int) -> Bool { (range.upperBound - range.lowerBound) / one(step) >= many }
    /// By fives and tens it went only to be quicker. Other steps have their meaning, as eight bars or a quarter of one: these stay.
    private static func one(_ step: Int) -> Int { [5: 1, 10: 1, 20: 4, 50: 10, 100: 20][step] ?? step }

    /// `step`: how far a plus went. The ends are always among them; where there is none, the wheel has the first two thousand.
    init(_ range: ClosedRange<Int>, step: Int = 1) {
        let by = Self.one(step), last = range.lowerBound + min(range.upperBound - range.lowerBound, 2000 * by)
        let whole = stride(from: range.lowerBound / by * by, through: last, by: by).filter { $0 > range.lowerBound && $0 < last }
        (self.range, jump, all) = (range, 10 * by, [range.lowerBound] + whole + (last > range.lowerBound ? [last] : []))
    }
    /// Before the first number one stop that stands for none, ten before it.
    init(noneOr numbers: ClosedRange<Int>) { (range, jump, all) = (numbers.lowerBound - 10...numbers.upperBound, 10, [numbers.lowerBound - 10] + numbers) }
    /// Every number up to a hundred, above it each tenth one.
    init(upTo most: Int) {
        (range, jump) = (1...max(1, most), 10)
        all = Array(1...max(1, min(100, most))) + (most > 100 ? stride(from: 110, to: most, by: 10) + [most] : [])
    }

    /// Where the wheel stands: at the nearest one, for a number outside at the end.
    func place(of value: Int) -> Int {
        guard let next = all.firstIndex(where: { $0 >= value }) else { return all.count - 1 }
        return next > 0 && value - all[next - 1] < all[next] - value ? next - 1 : next
    }
    /// With the button on the left (-1) or on the right (1): to the end at most, and none from there.
    func jumped(_ value: Int, _ way: Int) -> Int? {
        if way > 0 { return value < range.upperBound ? min(range.upperBound, max(range.lowerBound, value) + jump) : nil }
        return value > range.lowerBound ? max(range.lowerBound, min(range.upperBound, value) - jump) : nil
    }
    /// The next place for VoiceOver, or the one before; none beyond the ends and while it is off.
    func beside(_ place: Int, _ way: Int, isOn: Bool) -> Int? { isOn && all.indices.contains(place + way) ? place + way : nil }
}

/// The wheel of the numbers between -10 and +10.
struct Spinner: View {
    let name: String, stops: Stops
    @Binding var value: Int
    /// What stands on the buttons, on the wheel and, for VoiceOver, for the number that is set.
    let by: String, label: (Int) -> String, text: (Int) -> String
    @ScaledMetric(relativeTo: .title3) private var width: CGFloat = 52

    /// On the wheel stands the number as the page writes it, or the name where it has one, as a key.
    init(_ name: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int = 1, text: @escaping (Int) -> String) { self.init(name, value, Stops(range, step: step), text: text) }
    init(_ name: String, _ value: Binding<Int>, _ stops: Stops, text: @escaping (Int) -> String) {
        let typing = Typing(range: stops.range, text: text), last = stops.all.last!, hasNumber = typing.isThere
        func said(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) }
        // By how much the number on the page changes, which may be a tenth of the one that is kept.
        self.init(name, value, stops, by: hasNumber && stops.range.contains(last - stops.jump) ? said(typing.shown(last) - typing.shown(last - stops.jump)) : "\(stops.jump)", label: { value in
            // What stands for none has no number, as "as it goes" before 20.
            if value > 1, value == stops.range.lowerBound, Typing.numbers(text(value)).isEmpty { return "–" }
            return hasNumber ? said(typing.shown(value)) : text(value)
        }, text: text)
    }
    init(_ name: String, _ value: Binding<Int>, _ stops: Stops, by: String, label: @escaping (Int) -> String, text: @escaping (Int) -> String) {
        (self.name, _value, self.stops, self.by, self.label, self.text) = (name, value, stops, by, label, text)
    }

    #if !RULES
    var body: some View {
        HStack(spacing: 8) {
            button(-1)
            Wheel(value: $value, stops: stops, name: name, label: label, text: text)
            button(1)
        }
    }

    private func button(_ way: Int) -> some View {
        let next = stops.jumped(value, way)
        return Button { if let next { value = next } } label: {
            Text((way < 0 ? "−" : "+") + by).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).fixedSize().padding(.horizontal, 6).frame(minWidth: width, minHeight: 44)
                .background(Color.button, in: .rect(cornerRadius: 10)).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(next == nil).accessibilityLabel("\(name), \(by) \(way < 0 ? "less" : "more")")
    }
    #endif
}

#if !RULES
/// A row with a spinner: beside the name and its explanation, or under them where that is too narrow. The number above it can be typed.
struct Spun: View {
    let words: Words, typed: TypedNumber, spinner: Spinner
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .title3) private var least: CGFloat = 250
    @ScaledMetric(relativeTo: .title3) private var width: CGFloat = 310

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                Named(words, stacked: true).frame(minWidth: least, idealWidth: least, maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 4) { typed.spoken; spinner }.frame(width: width)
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
            Spinner(words.name, $value, range, text: text)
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
/// `UIPickerView` turned by a quarter: momentum, settling and ticks are those of the Clock app. The greater numbers are on the right.
private struct Wheel: UIViewRepresentable {
    @Binding var value: Int
    let stops: Stops, name: String, label: (Int) -> String, text: (Int) -> String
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
        side.picker.selectRow(wanted, inComponent: 0, animated: !isOther && side.window != nil)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Side, context: Context) -> CGSize? {
        CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 380, height: height)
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
            label.font = UIFontMetrics(forTextStyle: .title3).scaledFont(for: .monospacedDigitSystemFont(ofSize: 20, weight: .regular))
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
            return digits
        }
        func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
            stands = row
            wheel.value = wheel.stops.all[row]
        }

        func turn(_ picker: UIPickerView, by step: Int) {
            guard let next = wheel.stops.beside(stands, step, isOn: picker.isUserInteractionEnabled) else { return }
            (stands, wheel.value) = (next, wheel.stops.all[next])
            picker.selectRow(next, inComponent: 0, animated: true)
        }
    }
}
#endif
