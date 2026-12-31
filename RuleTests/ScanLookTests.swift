import CoreImage
import Testing

/// What is said of a photo before it is read. The pictures are small: a page of 1400 x 1800 points takes 43 s without optimising.
@MainActor struct ScanLookTests {
    init() { begin() }

    /// Lines like the veins of a leaf: they fan out, at uneven distances. Soft, as before a background that is not sharp.
    private func leaf(_ radius: Double) -> CGImage {
        let c = CGContext(data: nil, width: 700, height: 900, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(red: 0.45, green: 0.65, blue: 0.3, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 700, height: 900)); c.setStrokeColor(red: 0.12, green: 0.25, blue: 0.08, alpha: 1)
        var y = 40.0, n = 0
        while y < 860 { c.setLineWidth(3 + Double(n * 7 % 5)); c.move(to: CGPoint(x: 0, y: y)); c.addQuadCurve(to: CGPoint(x: 700, y: y + Double(n * 13 % 90) - 45), control: CGPoint(x: 350, y: y + 60)); c.strokePath(); y += 12 + Double(n * 11 % 41); n += 1 }
        let i = CIImage(cgImage: c.makeImage()!); return CIContext().createCGImage(i.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: i.extent), from: i.extent)!
    }

    /// A staff with notes.
    private func staff(_ radius: Double) -> CGImage {
        let c = CGContext(data: nil, width: 700, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 700, height: 300)); c.setFillColor(gray: 0, alpha: 1)
        for line in 0..<5 { c.fill(CGRect(x: 40, y: 100 + 20 * Double(line), width: 620, height: 3)) }
        for note in 0..<4 { let x = 100 + 110 * Double(note), y = 100 + 10 * Double(note); c.fillEllipse(in: CGRect(x: x, y: y, width: 25, height: 19)); c.fill(CGRect(x: x + 22, y: y + 10, width: 3, height: 62)) }
        let i = CIImage(cgImage: c.makeImage()!); return radius == 0 ? c.makeImage()! : CIContext().createCGImage(i.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: i.extent), from: i.extent)!
    }

    @Test func sharpMusicIsNotBlurred() throws {
        let ink = try #require(ScanInk(staff(0)))
        #expect(ink.staves.count == 1 && !ink.isBlurred, "\(ink.staves.map(\.strength)), \(ink.edge)")
    }

    @Test func softMusicIsBlurred() throws {
        let ink = try #require(ScanInk(staff(4)))
        #expect(ink.staves.count == 1 && ink.isBlurred, "\(ink.staves.map(\.strength)), \(ink.edge)")
    }

    /// It is as soft as blurred music, and some of its lines are taken for staves.
    @Test func aLeafIsNotAskedAbout() throws {
        let ink = try #require(ScanInk(leaf(3)))
        #expect(!ink.staves.isEmpty && ink.edge > 4.3 && !ink.isBlurred, "\(ink.staves.map(\.strength)), \(ink.edge)")
    }
}
