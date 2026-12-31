import SwiftUI
import UIKit

/// A tempo: a few usual ones to tap, and under them iOS's own picker wheel, laid on its side so that it takes one line.
struct Tempo: Row {
    @Environment(\.isTight) private var isTight
    let words: Words
    @Binding var value: Int
    let range: ClosedRange<Int>
    let text: (Int) -> String

    static let usual = [30, 60, 90, 120, 160, 200]

    init(_ words: Words, usual: Int?, _ value: Binding<Int>, _ range: ClosedRange<Int>, text: @escaping (Int) -> String) {
        (self.words, _value, self.range, self.text) = (words.usual(usual.map(text)), value, range, text)
    }
    init(_ name: String, _ about: String?, usual: Int?, _ value: Binding<Int>, _ range: ClosedRange<Int>, text: @escaping (Int) -> String) {
        self.init(Words(name, about), usual: usual, value, range, text: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            (isTight ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))) {
                Text(words.name)
                Text(text(value)).foregroundStyle(.secondary).monospacedDigit().multilineTextAlignment(isTight ? .leading : .trailing).frame(maxWidth: .infinity, alignment: isTight ? .leading : .trailing)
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
            Wheel(value: $value, range: range, name: words.name, text: text)
        }
    }

    private func presets(_ tempos: [Int]) -> some View {
        ForEach(tempos.filter(range.contains), id: \.self) { tempo in
            Button { value = tempo } label: { Text("\(tempo)").monospacedDigit().lineLimit(1).fixedSize().frame(minWidth: 34) }
                .buttonStyle(.bordered).accessibilityLabel("\(tempo), \(words.name)")
        }
    }
}

/// `UIPickerView` turned by a quarter: momentum, settling and ticks are those of the Clock app. The greater numbers are on the right.
private struct Wheel: UIViewRepresentable {
    @Binding var value: Int
    let range: ClosedRange<Int>, name: String, text: (Int) -> String
    /// From one number to the next, and how high the line is.
    @ScaledMetric(relativeTo: .title3) private var spacing: CGFloat = 46
    @ScaledMetric(relativeTo: .title3) private var height: CGFloat = 40

    func makeCoordinator() -> Keeper { Keeper(self) }

    func makeUIView(context: Context) -> Side {
        let side = Side()
        (side.picker.dataSource, side.picker.delegate) = (context.coordinator, context.coordinator)
        side.turn = { [keeper = context.coordinator] in keeper.turn(side.picker, by: $0) }
        side.picker.selectRow(context.coordinator.stands - range.lowerBound, inComponent: 0, animated: false)
        return side
    }

    func updateUIView(_ side: Side, context: Context) {
        let keeper = context.coordinator, before = keeper.wheel
        keeper.wheel = self
        (side.accessibilityLabel, side.accessibilityValue) = (name, text(value))
        side.picker.isUserInteractionEnabled = context.environment.isEnabled
        side.alpha = context.environment.isEnabled ? 1 : 0.4
        side.accessibilityTraits = context.environment.isEnabled ? .adjustable : [.adjustable, .notEnabled]
        let isOther = before.range != range || before.spacing != spacing
        if isOther { side.picker.reloadAllComponents() }
        // Only what was set elsewhere moves it: a wheel that is turning is left alone.
        let wanted = min(range.upperBound, max(range.lowerBound, value))
        guard isOther || wanted != keeper.stands else { return }
        keeper.stands = wanted
        side.picker.selectRow(wanted - range.lowerBound, inComponent: 0, animated: !isOther && side.window != nil)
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
        /// The number that the wheel stands on, or turns to.
        var stands: Int

        init(_ wheel: Wheel) { (self.wheel, stands) = (wheel, min(wheel.range.upperBound, max(wheel.range.lowerBound, wheel.value))) }

        func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
        func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { wheel.range.count }
        func pickerView(_ pickerView: UIPickerView, rowHeightForComponent component: Int) -> CGFloat { wheel.spacing }
        func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int) -> CGFloat { wheel.height }
        func pickerView(_ pickerView: UIPickerView, viewForRow row: Int, forComponent component: Int, reusing view: UIView?) -> UIView {
            let digits = view as? Digits ?? Digits(), number = wheel.range.lowerBound + row
            digits.label.text = "\(number)"
            return digits
        }
        func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
            stands = wheel.range.lowerBound + row
            wheel.value = stands
        }

        func turn(_ picker: UIPickerView, by step: Int) {
            let next = stands + step
            guard picker.isUserInteractionEnabled, wheel.range.contains(next) else { return }
            (stands, wheel.value) = (next, next)
            picker.selectRow(next - wheel.range.lowerBound, inComponent: 0, animated: true)
        }
    }
}
