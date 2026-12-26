import AppKit
let size = 1024.0
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.45, blue: 0.95, alpha: 1),
           ending: NSColor(srgbRed: 0.10, green: 0.22, blue: 0.62, alpha: 1))!
    .draw(in: NSRect(x: 0, y: 0, width: size, height: size), angle: -90)
let configuration = NSImage.SymbolConfiguration(pointSize: 520, weight: .medium)
    .applying(.init(paletteColors: [.white]))
let symbol = NSImage(systemSymbolName: "ear", accessibilityDescription: nil)!.withSymbolConfiguration(configuration)!
symbol.draw(in: NSRect(x: (size - symbol.size.width) / 2, y: (size - symbol.size.height) / 2,
                       width: symbol.size.width, height: symbol.size.height))
let image = NSBitmapImageRep(cgImage: context.makeImage()!)
try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
