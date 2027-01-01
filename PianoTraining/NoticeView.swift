import SwiftUI

/// What the app says without being asked (`Notices`), above every page: at the upper edge, where a tap or a swipe up takes it away, or as a pop-up that waits.
struct NoticeView: View {
    private let notices = Notices.shared
    /// How far a finger has drawn it.
    @GestureState(resetTransaction: Transaction(animation: .default)) private var pulled = 0.0

    var body: some View {
        ZStack(alignment: notices.holds ? .center : .top) {
            Color.clear
            if let notice = notices.open {
                if notices.holds {
                    Color.black.opacity(0.18).ignoresSafeArea().transition(.opacity)
                    popUp(notice).transition(.opacity)
                } else {
                    // Below the bar with the buttons.
                    toast(notice).padding(.top, 54).transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .animation(notices.settings.moving, value: notices.open?.id)
        .allowsHitTesting(notices.open != nil)
    }

    private func toast(_ notice: Notices.Notice) -> some View {
        HStack(spacing: 14) {
            Button { notices.dismiss() } label: {
                HStack(spacing: 14) {
                    Image(systemName: notice.icon).foregroundStyle(.secondary)
                    Text(notice.text).lineLimit(1).minimumScaleFactor(0.7)
                    if notice.button == nil { Image(systemName: "xmark").font(.callout).foregroundStyle(.secondary) }
                }
                .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(notice.text).accessibilityHint("Takes it away")
            if let button = notice.button { Button(button) { notices.accept() }.buttonStyle(.tall) }
        }
        .font(.title3)
        .padding(.horizontal, 20)
        .background(Color.card, in: .capsule)
        .overlay { Capsule().strokeBorder(Color.track, lineWidth: 1) }
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .padding(.horizontal, 24)
        .offset(y: min(0, pulled))
        .simultaneousGesture(DragGesture(minimumDistance: 8).updating($pulled) { value, pulled, _ in pulled = value.translation.height }.onEnded { if $0.predictedEndTranslation.height < -30 { notices.dismiss() } })
    }

    private func popUp(_ notice: Notices.Notice) -> some View {
        VStack(spacing: 20) {
            Image(systemName: notice.icon).font(.system(size: 34)).foregroundStyle(.secondary)
            Text(notice.text).font(.title2).multilineTextAlignment(.center)
            HStack(spacing: 16) {
                if let button = notice.button {
                    ActButton("Not now", .left, notices.settings) { notices.dismiss() }
                    ActButton(button, .right, notices.settings) { notices.accept() }
                } else {
                    ActButton("Go on", .confirm, notices.settings) { notices.dismiss() }
                }
            }
        }
        .padding(28).frame(maxWidth: 460)
        .background(Color.paper, in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
        .padding(24)
        .accessibilityAddTraits(.isModal)
    }
}

/// One of the buttons that a pedal or a key presses too: its name, and under it which one.
struct ActButton: View {
    let name: String, act: Act, settings: Settings
    let action: () -> Void

    init(_ name: String, _ act: Act, _ settings: Settings, action: @escaping () -> Void) { (self.name, self.act, self.settings, self.action) = (name, act, settings, action) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(name).font(.title3.bold())
                Text(Act.title(settings[act: act])).font(.caption).opacity(0.75)
            }
            .lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 116)
        }
        .buttonStyle(.main)
        .accessibilityLabel(name).accessibilityHint(Act.title(settings[act: act]))
    }
}

/// The player's own verdict: right or wrong, where, and then the app's beside it. It stands where the sign of the pedal does.
struct VerdictPanel: View {
    let verdict: OwnVerdict
    let subject: Subject
    let settings: Settings

    var body: some View {
        HStack(spacing: 16) {
            switch verdict.stage {
            case .asked:
                ActButton("Incorrect", .left, settings) { verdict.act(.left) }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { words("How did it go?").layoutPriority(1); skip.buttonStyle(.tall) }
                    VStack(spacing: 0) { words("How did it go?"); skip.font(.callout).buttonStyle(.borderless) }
                }
                ActButton("Correct", .right, settings) { verdict.act(.right) }
            case .marking:
                ActButton("Back", .left, settings) { verdict.act(.left) }
                words(verdict.marks.isEmpty ? "Where was it? Tap the place, or play its key" : "\(counted(verdict.marks.count, "place")) marked")
                ActButton("Confirm", .right, settings) { verdict.act(.right) }
            case .told:
                let tally = OwnVerdict.tally(subject)
                if verdict.differs { ActButton("Mine is right", .left, settings) { verdict.act(.left) } }
                words(verdict.said ?? " ", "Your verdict was right \(tally.agreed) of \(tally.asked) times")
                ActButton("Continue", .confirm, settings) { verdict.act(.confirm) }
            case nil: EmptyView()
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity).frame(height: 72)
        .background(Color.card)
    }

    private var skip: some View { Button("Skip") { verdict.skip() }.lineLimit(1).fixedSize().accessibilityHint("Goes on without your verdict") }

    private func words(_ text: String, _ more: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(text).font(.title3)
            if let more { Text(more).font(.callout).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
    }
}

/// Whether the player's own verdict comes first: of one training, or of all in a list.
struct VerdictRows: Rowed {
    @Stored var settings
    var subject: Subject?
    static let about = "After each exercise or answer you say first whether it was right, and if not, where it went wrong. Then the app shows its own verdict beside yours. “Skip” leaves yours out. In free tempo nothing is judged, so you are not asked. The app's counts for levels, tempo and Automatic practice; where yours is another one, “Mine is right” makes yours count."

    private func isJudged(_ subject: Subject) -> Bool {
        switch subject { case .byEar: !settings.byEar.isFree; case .harmony: settings.harmony.hasBeat(settings.autoHarmony); default: true }
    }

    var rows: some Part {
        if let subject {
            Section {
                // What is looked for in free tempo is not judged as a whole.
                Only(subject.hasVerdict) {
                    When(isJudged(subject), "Free tempo", "off") { Toggle("Your own verdict first", Self.about + (subject == .others ? " In a check-up it does not ask." : ""), isOn: asks(subject)) }
                }
                Aside { if !subject.hasVerdict || settings.asksVerdict(subject) && isJudged(subject) { nearness } }
            }
        } else {
            Section {
                Aside {
                    HStack(spacing: 24) {
                        Button("All") { (settings.verdictEverywhere, settings.verdictIn) = (true, []) }
                        Button("None") { (settings.verdictEverywhere, settings.verdictIn) = (false, []) }
                    }
                    .buttonStyle(.borderless)
                }
                Each(Subject.there.filter(\.hasVerdict)) { Toggle($0.title, "The app asks for your verdict in this training.", isOn: asks($0)) }
                nearness
            } footer: { Text(Self.about) }
        }
    }

    private var nearness: some Row {
        Choice("A mistake counts as found when you mark", "How near your mark has to be to the mistake, in the same hand. For a key too many either hand counts.", Nearness.allCases, $settings.verdictNear) { $0.rawValue }
    }

    private func asks(_ subject: Subject) -> Binding<Bool> { Binding { settings.asksVerdict(subject) } set: { settings.askVerdict($0, in: subject) } }
}

/// What the app says without being asked: when, how and for how long.
struct NoticeRows: Rowed {
    @Stored var settings

    var rows: some Part {
        let first = Settings.first
        Section {
            Number("Suggests a break after", "The same reminder outside Automatic practice, which has its own number. It comes before the next exercise or question, never during one.", usual: first.otherBreak, $settings.otherBreak, 0...120, step: 5) { $0 == 0 ? "never" : "\($0) min" }
            Number("Time without practice that is a break", "After this long the minutes until the next reminder begin anew.", usual: first.breakLength, $settings.breakLength, 1...30) { "\($0) min" }
            Toggle("Messages wait for you", "A message stands in the middle of the page, and practice waits before the count-off until you take it away. Off: it stands at the upper edge and stops nothing.", isOn: $settings.noticeHolds)
            When(!settings.noticeHolds, "Messages wait for you", "off") { Number("A message stands for", "Then it goes by itself; with the first key, a tap or the pedal it goes earlier.", usual: first.noticeSeconds, $settings.noticeSeconds, 3...30) { "\($0) s" } }
        } footer: { Text("How messages look holds for Automatic practice, too.") }
    }
}
