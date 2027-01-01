import SwiftUI

/// What was touched last in the editor, for its log.
@MainActor enum Touched { static var name = "" }

/// A button that shows its sign as it looks on the page, or a word or a picture. A single word becomes smaller where it has no room; in two lines it would break.
struct SignButton: View {
    let name: String
    var glyphs: [UInt16] = [], text: String?, image: String?
    var isOn = false
    let go: () -> Void

    init(_ name: String, glyphs: [UInt16] = [], text: String? = nil, image: String? = nil, isOn: Bool = false, go: @escaping () -> Void) { (self.name, self.glyphs, self.text, self.image, self.isOn, self.go) = (name, glyphs, text, image, isOn, go) }
    init(_ sign: NoteSign, isOn: Bool = false, go: @escaping () -> Void) { self.init(sign.name, glyphs: sign.glyphs, text: sign.text, isOn: isOn, go: go) }

    var body: some View {
        Button { Touched.name = name; go() } label: {
            Group {
                if !glyphs.isEmpty { SignPicture(glyphs: glyphs).padding(.horizontal, 4) } else if let image { Image(systemName: image) } else { Text(text ?? name).font(.callout).lineLimit((text ?? name).contains(" ") ? 2 : 1).multilineTextAlignment(.center).minimumScaleFactor(0.6).padding(.horizontal, 3) }
            }
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .background(isOn ? Color.button : Color.paper, in: .rect(cornerRadius: 8))
            .foregroundStyle(Color.primary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Signs of the music font side by side, as large as there is room.
struct SignPicture: View {
    let glyphs: [UInt16]
    var body: some View {
        Canvas { context, size in
            var all = Path(), x = 0.0
            // The wave of a rolled chord stands upright before its chord, as on the page.
            let isWave = [0xEAA9, 0xEAAA].contains(glyphs[0]) && glyphs.count > 1
            for code in glyphs {
                let path = Glyph.path(code)
                all.addPath(path.offsetBy(dx: x, dy: 0))
                x += path.boundingRect.maxX + ((0xEAA0...0xEAAF).contains(code) || [0xE656, 0xE672].contains(code) ? 0 : 0.1)
            }
            if isWave {
                all = all.applying(CGAffineTransform(rotationAngle: -.pi / 2))
                let wave = all.boundingRect, head = Glyph.path(0xE0A4)
                for place in 0..<3 { all.addPath(head.offsetBy(dx: wave.maxX + 0.4, dy: wave.maxY - 0.6 - Double(place) * max(1, (wave.height - 1.2) / 2))) }
            }
            let box = all.boundingRect, scale = min(9, 0.62 * size.height / max(box.height, 1.4), size.width / max(box.width, 0.1))
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            context.fill(all.offsetBy(dx: -box.midX, dy: -box.midY), with: .foreground)
        }
    }
}

/// All signs with their names and meanings: behind the info button of the editor, and in Theory.
struct SignsPage: OpenPage {
    /// Also how the editor itself is used.
    var showsWays = false

    var body: some View {
        PaperList {
            if showsWays {
                ForEach(EditorWays.all, id: \.title) { part in
                    Section(part.title) {
                        ForEach(part.ways, id: \.self) { way in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(way.name)
                                Text(way.text).font(.body).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            ForEach(NoteSign.Group.allCases.filter { !NoteSign.group($0).isEmpty }, id: \.self) { group in
                Section(group.rawValue) {
                    ForEach(NoteSign.group(group)) { sign in
                        HStack(spacing: 16) {
                            Group { if sign.glyphs.isEmpty { Text(sign.text ?? "").lineLimit(1).minimumScaleFactor(0.5) } else { SignPicture(glyphs: sign.glyphs) } }.frame(width: 72, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sign.name)
                                Text(sign.meaning).font(.body).foregroundStyle(.secondary)
                                Text(sign.judged.rawValue).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .font(.title3)
        .navigationTitle("Signs")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One line of the picture that was read, with what is chosen.
struct ScanLine: View {
    let picture: CGImage, frame: CGRect
    /// Where the chosen notes were seen, and the ground of chosen bars.
    var marks: [CGPoint] = [], ground: CGRect?
    /// A place in the picture that was touched.
    let tap: (CGPoint) -> Void

    var body: some View {
        if let part = picture.cropping(to: frame) {
            Image(decorative: part, scale: 1).resizable().interpolation(.high)
                .aspectRatio(frame.width / frame.height, contentMode: .fit)
                .overlay {
                    GeometryReader { area in
                        let scale = area.size.width / frame.width, ring = max(16, 0.022 * CGFloat(picture.width) * scale)
                        if let ground { RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.16)).frame(width: ground.width * scale, height: ground.height * scale).position(x: (ground.midX - frame.minX) * scale, y: (ground.midY - frame.minY) * scale) }
                        ForEach(marks.indices, id: \.self) { index in
                            Circle().stroke(Color.accentColor, lineWidth: 2.5).frame(width: ring, height: ring).position(x: (marks[index].x - frame.minX) * scale, y: (marks[index].y - frame.minY) * scale)
                        }
                    }
                    .allowsHitTesting(false)
                }
                .overlay {
                    GeometryReader { area in
                        Color.clear.contentShape(.rect).gesture(SpatialTapGesture().onEnded { value in
                            let scale = frame.width / area.size.width
                            tap(CGPoint(x: frame.minX + value.location.x * scale, y: frame.minY + value.location.y * scale))
                        })
                    }
                }
                .clipShape(.rect(cornerRadius: 6))
                .accessibilityElement().accessibilityLabel("Picture")
        }
    }
}
