import SwiftUI

/// No page is drawn on the Mac. What it shows, and when, is in the target all the same: the rows of the settings with their words, their limits and what they change (Tree.swift, Rows.swift).
extension View { var body: EmptyView { EmptyView() } }
struct PaperForm<Content: View>: View { @ViewBuilder let content: Content }
struct CourseView: View { let course: Course }
extension View { func spot(_ name: String) -> some View { self } }
extension Subject { var color: Color { .black } }

/// The keyboard that is connected, as the settings ask for it.
struct Keyboard: Identifiable, Equatable { let id: String, name: String, online: Bool }
@MainActor @Observable final class Midi {
    var connected: Keyboard?
    var receives = false
    var selectedID: String?
}
