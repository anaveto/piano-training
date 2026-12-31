import CoreImage
import Testing

/// What is said of a photo before it is read.
@MainActor struct ScanLookTests {
    init() { begin() }

    /// Lines like the veins of a leaf: they fan out, at uneven distances. Soft, as before a background that is not sharp.
    private func leaf(_ radius: Double) -> CGImage {
        let c = CGContext(data: nil, width: 1400, height: 1800, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(red: 0.45, green: 0.65, blue: 0.3, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 1400, height: 1800)); c.setStrokeColor(red: 0.12, green: 0.25, blue: 0.08, alpha: 1)
        var y = 40.0, n = 0
        while y < 1760 { c.setLineWidth(3 + Double(n * 7 % 5)); c.move(to: CGPoint(x: 0, y: y)); c.addQuadCurve(to: CGPoint(x: 1400, y: y + Double(n * 13 % 90) - 45), control: CGPoint(x: 700, y: y + 60)); c.strokePath(); y += 12 + Double(n * 11 % 41); n += 1 }
        let i = CIImage(cgImage: c.makeImage()!); return CIContext().createCGImage(i.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: i.extent), from: i.extent)!
    }

    /// Four staves with notes.
    private func staves(_ radius: Double) -> CGImage {
        let c = CGContext(data: nil, width: 1400, height: 1800, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 1400, height: 1800)); c.setFillColor(gray: 0, alpha: 1)
        for staff in 0..<4 { let y = 300 + 340 * Double(staff); for line in 0..<5 { c.fill(CGRect(x: 100, y: y + 20 * Double(line), width: 1200, height: 3)) }
            for note in 0..<10 { c.fillEllipse(in: CGRect(x: 200 + 110 * Double(note), y: y + 10 * Double(note % 8), width: 25, height: 19)); c.fill(CGRect(x: 222 + 110 * Double(note), y: y + 10 * Double(note % 8) + 10, width: 3, height: 62)) } }
        let i = CIImage(cgImage: c.makeImage()!); return radius == 0 ? c.makeImage()! : CIContext().createCGImage(i.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: i.extent), from: i.extent)!
    }

    /// Whether it is blurred is asked of music, not of a leaf with lines that are taken for staves.
    @Test func onlyMusicIsBlurred() throws {
        let sharp = try #require(ScanInk(staves(0))), soft = try #require(ScanInk(staves(4))), other = try #require(ScanInk(leaf(2)))
        #expect(sharp.staves.count == 4 && !sharp.isBlurred, "\(sharp.staves.map(\.strength)), \(sharp.edge)")
        #expect(soft.staves.count == 4 && soft.isBlurred, "\(soft.staves.map(\.strength)), \(soft.edge)")
        #expect(!other.staves.isEmpty && other.edge > 4.3 && !other.isBlurred, "\(other.staves.map(\.strength)), \(other.edge)")
    }
}
