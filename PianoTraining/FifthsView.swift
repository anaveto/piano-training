import SwiftUI

/// The circle of fifths, major keys outside and minor ones inside, C at the top. It is blank but for what the question names; what is asked for is circled,
/// and gets its name with the answer. Then its signature stands in the middle.
struct FifthsView: View {
    let circle: Fifths
    /// So many moments of the answer are right; all of it may be seen.
    let done: Int, isOpen: Bool
    /// What is right and may be seen has this colour.
    let right: Color
    /// Where the answer is a place of the circle: it is tapped.
    var tap: ((Int) -> Void)?

    static let ring = PlayedView.ring
    /// Shares of the radius: the outer edge of the minor keys, and the hole in the middle.
    static let border = 0.71, hole = 0.44

    private var found: [Fifths.Field] { isOpen ? circle.asked : Array(circle.asked.prefix(done)) }
    private var rings: [[Fifths.Field]] { isOpen ? [] : circle.rings(done) }
    private func names(_ field: Fifths.Field) -> [String] { found.contains(field) || isOpen && circle.told.contains(field) ? field.names : circle.given.filter { Fifths.Field($0) == field }.map(\.name) }

    var body: some View {
        GeometryReader { area in
            let radius = max(1, min(area.size.width, area.size.height) / 2 - 3), middle = CGPoint(x: area.size.width / 2, y: area.size.height / 2)
            ZStack {
                Canvas { context, _ in draw(context, middle, radius) }
                if isOpen, let sharps = circle.signature { centre(sharps, radius).position(middle) }
                if let tap, !isOpen { places(middle, radius, tap) }
            }
        }
        .accessibilityElement(children: tap == nil || isOpen ? .ignore : .contain)
        .accessibilityLabel("Circle of fifths")
        .accessibilityValue(told)
    }

    /// What the picture shows, in words.
    var told: String {
        let circled = rings.joined().map(\.place), named = Fifths.Field.all.filter { !names($0).isEmpty }.map { "\($0.where), \(names($0).joined(separator: " or "))" }
        return ((circled.isEmpty ? [] : ["Circled: " + rings.joined().map(\.where).joined(separator: " and ")]) + (named.isEmpty ? ["No names"] : named)).joined(separator: ". ")
    }

    /// The middle of a field.
    static func point(_ field: Fifths.Field, _ middle: CGPoint, _ radius: Double) -> CGPoint {
        let angle = Double(field.place) * .pi / 6, far = radius * (field.isMinor ? (hole + border) / 2 : (border + 1) / 2)
        return CGPoint(x: middle.x + far * sin(angle), y: middle.y - far * cos(angle))
    }

    private func shape(_ field: Fifths.Field, _ middle: CGPoint, _ radius: Double) -> Path {
        let from = Angle.degrees(30 * Double(field.place) - 105), to = from + .degrees(30), (low, high) = field.isMinor ? (Self.hole, Self.border) : (Self.border, 1)
        return Path {
            $0.addArc(center: middle, radius: radius * high, startAngle: from, endAngle: to, clockwise: false)
            $0.addArc(center: middle, radius: radius * low, startAngle: to, endAngle: from, clockwise: true)
            $0.closeSubpath()
        }
    }

    private func draw(_ context: GraphicsContext, _ middle: CGPoint, _ radius: Double) {
        for field in Fifths.Field.all {
            let path = shape(field, middle, radius), own = names(field)
            context.fill(path, with: .color(found.contains(field) ? right : field.isMinor ? Color(hex: 0xE3E8E6) : .card))
            context.stroke(path, with: .color(Color(hex: 0xB9AF9F)), lineWidth: 1)
            for (number, name) in own.enumerated() {
                let size = radius * (own.count > 1 ? field.isMinor ? 0.082 : 0.1 : field.isMinor ? 0.105 : 0.145), at = Self.point(field, middle, radius)
                context.draw(Text(name).font(.system(size: size, weight: field.isMinor ? .medium : .semibold)).foregroundStyle(Color.primary), at: CGPoint(x: at.x, y: at.y + (Double(number) - Double(own.count - 1) / 2) * 1.15 * size))
            }
        }
        for ring in rings {
            // One field, or a major key together with the minor one inside it.
            let points = ring.map { Self.point($0, middle, radius) }, half = 0.125 * radius
            var path = Path()
            path.move(to: points[0])
            path.addLine(to: points.last!)
            let round = ring.count == 1 ? Path(ellipseIn: CGRect(x: points[0].x - half, y: points[0].y - half, width: 2 * half, height: 2 * half)) : path.strokedPath(StrokeStyle(lineWidth: 2 * half, lineCap: .round))
            context.stroke(round, with: .color(Self.ring), lineWidth: max(3, 0.022 * radius))
        }
    }

    /// The signature of what was asked for, as it stands on the staff, and how many signs that are.
    private func centre(_ sharps: Int, _ radius: Double) -> some View {
        let side = 2 * Self.hole * radius
        return VStack(spacing: 0.02 * radius) {
            NotationView(moments: [], room: .init(steps: 30...38, count: 1), signature: sharps, clef: .treble).frame(width: 0.86 * side, height: 0.46 * side)
            Text(Fifths.signs(sharps)).font(.system(size: 0.1 * radius, weight: .medium)).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: 0.72 * side)
        }
    }

    /// Each place as a button, the major key and the minor one together.
    private func places(_ middle: CGPoint, _ radius: Double, _ tap: @escaping (Int) -> Void) -> some View {
        ForEach(0..<12, id: \.self) { place in
            let path = shape(.init(place: place, isMinor: false), middle, radius).union(shape(.init(place: place, isMinor: true), middle, radius)), box = path.boundingRect
            Button { tap(place) } label: { Color.clear.frame(width: box.width, height: box.height).contentShape(path.offsetBy(dx: -box.minX, dy: -box.minY)) }
                .buttonStyle(.plain).accessibilityLabel(Fifths.where(place)).position(x: box.midX, y: box.midY)
        }
    }
}
