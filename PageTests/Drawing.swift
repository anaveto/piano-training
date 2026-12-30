import SwiftUI
import Testing
@testable import PianoTraining

/// A page in a window of the app, as large as an iPad, set up with its data and drawn: nothing is tapped to reach it.
@MainActor final class Drawn {
    /// Something that can be tapped, by its place in the tree of what the page tells.
    struct Control { let name: String, frame: CGRect, path: [Int] }

    static let upright = CGSize(width: 820, height: 1180), across = CGSize(width: 1180, height: 820)
    let window: UIWindow, size: CGSize

    init(_ page: some View, _ size: CGSize) {
        self.size = size
        // Else SwiftUI tells nothing of what is on the page. The same way as https://github.com/cashapp/AccessibilitySnapshot (ASAccessibilityEnabler.m).
        let library = (ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? "") + "/usr/lib/libAccessibility.dylib"
        if let enable = dlsym(dlopen(library, RTLD_LOCAL | RTLD_NOW), "_AXSSetAutomationEnabled") { unsafeBitCast(enable, to: (@convention(c) (Int32) -> Void).self)(1) }
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: page)
        window.isHidden = false
        window.layoutIfNeeded()
    }

    var picture: UIImage { UIGraphicsImageRenderer(size: size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) } }

    /// Every element of the page with its name, in window coordinates.
    func walk(_ visit: (NSObject, String, CGRect, [Int]) -> Void) {
        func go(_ one: NSObject, _ path: [Int]) {
            if let view = one as? UIView, view.isHidden || view.alpha == 0 { return }
            if one.isAccessibilityElement { visit(one, one.accessibilityLabel ?? "", window.convert(one.accessibilityFrame, from: nil), path) }
            var children = (one.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            if children.isEmpty { let count = one.accessibilityElementCount(); if count != NSNotFound, count > 0 { children = (0..<count).compactMap { one.accessibilityElement(at: $0) as? NSObject } } }
            if children.isEmpty { children = (one as? UIView)?.subviews ?? [] }
            for (number, child) in children.enumerated() { go(child, path + [number]) }
        }
        go(window, [])
    }
}
