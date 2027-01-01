import SwiftUI

/// No page is drawn on the Mac. What it shows, and when, is in the target all the same: the rows of the settings with their words, their limits and what they change (Tree.swift, Rows.swift).
extension View { var body: EmptyView { EmptyView() } }
struct PaperForm<Content: View>: View { @ViewBuilder let content: Content }
struct CourseView: View { let course: Course }
extension View { func spot(_ name: String) -> some View { self } }
extension Subject { var color: Color { .black } }
struct Segments<Value: Hashable>: View { init(_ name: String, _ values: [Value], _ chosen: Binding<Value>, _ title: @escaping (Value) -> String) {} }
extension EnvironmentValues { var isTight: Bool { false } }
