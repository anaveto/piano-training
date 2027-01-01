import Foundation
import Observation
import Testing

/// A new keyboard is offered, and taken once it is paired. One that is paired is connected when it comes on, goes or comes back, and never becomes a new one.
@MainActor struct ConnectedTests {
    let cables: Cables, midi: Midi

    init() {
        begin()
        cables = Cables()
        midi = cables.start()
    }

    /// Paired in this order: the last one is the one in use.
    private func pair(_ all: Cables.Keys...) { for one in all { midi.select(Keyboard(id: one.uuid!, name: one.name, online: false)) } }
    /// Both are paired, and the small one was used last. They are off, and no one waits any more.
    private func bothAreOff() async {
        pair(Cables.piano, Cables.small)
        cables.on(Cables.piano, Cables.small)
        cables.off(Cables.piano, Cables.small)
        await cables.wait(600)
        cables.clear()
    }

    // MARK: New ones

    @Test func aNewOneIsNotTakenWithoutAWord() async {
        #expect(midi.isLooking && midi.shown.isEmpty)
        cables.on(Cables.piano)
        #expect(midi.offered.map(\.name) == ["CA701 MIDI"] && !midi.isLooking)
        await cables.wait(60)
        #expect(midi.connected == nil && cables.heard.isEmpty && midi.shown.isEmpty)
    }

    /// The user, 31 December 2026: the small keyboard was not offered on the first page beside the piano, only the piano stood there.
    @Test func aNewOneIsOfferedBesideThePiano() {
        cables.on(Cables.piano)
        pair(Cables.piano)
        cables.on(Cables.small)
        #expect(midi.offered.map(\.name) == ["SMK25Mini"] && midi.shown.map(\.name) == ["CA701 MIDI"])
        #expect(midi.connected?.name == "CA701 MIDI" && cables.heard == [11], "the new one takes over by itself")
    }

    /// "All keyboards should be on the home screen": those that are paired, whether they are on or off, and which one is in use.
    @Test func allPairedOnesStandThere() {
        pair(Cables.small, Cables.piano)
        cables.on(Cables.piano)
        #expect(midi.shown.map(\.name) == ["CA701 MIDI", "SMK25Mini"] && midi.offered.isEmpty)
        #expect(midi.state(of: Cables.pianoID) == "Connected" && midi.state(of: Cables.smallID) == "Disconnected")
        cables.on(Cables.small)
        #expect(midi.state(of: Cables.pianoID) == "Connected" && midi.state(of: Cables.smallID) == "On")
        #expect(midi.keyboards == [Keyboard(id: Cables.pianoID, name: "CA701 MIDI", online: true), Keyboard(id: Cables.smallID, name: "SMK25Mini", online: true)])
    }

    /// The one in use stands out also while it is off; the sign of the connection comes with it.
    @Test func howThePairedOnesStandThere() {
        pair(Cables.small, Cables.piano)
        func looks() -> [String] { midi.shown.map { let own = midi.look($0); return own.spoken + (own.isUsed ? ", used" : "") + (own.isConnected ? ", on" : "") } }
        #expect(looks() == ["CA701 MIDI, Disconnected, used", "SMK25Mini, Disconnected"])
        cables.on(Cables.small, Cables.piano)
        #expect(looks() == ["CA701 MIDI, Connected, used, on", "SMK25Mini, On"])
    }

    /// Its name tells how many keys it has, or the user does; the settings go by that.
    @Test(arguments: [(nil, 25), (49, 49)] as [(Int?, Int)]) func pairedItHasItsKeys(_ chosen: Int?, _ keys: Int) throws {
        cables.on(Cables.small)
        midi.select(try #require(midi.offered.first), keys: chosen)
        #expect(midi.connected?.name == "SMK25Mini" && midi.receives && cables.heard == [21])
        #expect(cables.settings.keyCount == keys)
    }

    // MARK: Hidden ones

    /// A new one that is not wanted is gone from the first page, also when it is switched on again. The settings keep it, and from there it is offered again.
    @Test func aNewOneIsHidden() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.piano)
        midi.hide(midi.offered[0])
        func isGone() -> Bool { midi.offered.isEmpty && midi.shown.map(\.name) == ["CA701 MIDI"] && midi.listed.map(\.name) == ["CA701 MIDI"] && midi.hidden.map(\.name) == ["SMK25Mini"] }
        #expect(isGone())
        cables.off(Cables.small)
        #expect(isGone(), "it is off")
        cables.on(Cables.small)
        #expect(isGone() && midi.connected?.name == "CA701 MIDI")
        midi.show(midi.hidden[0])
        #expect(midi.offered.map(\.name) == ["SMK25Mini"] && midi.hidden.isEmpty && midi.shown.map(\.name) == ["CA701 MIDI"])
    }

    /// The user, 1 January 2027: "it should be possible to hide and unhide keyboards". The one in use is let go of, the other one that is on takes over after its three seconds; the hidden one is not taken again, whatever comes and goes.
    @Test func theOneInUseIsHidden() async {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.piano, Cables.small)
        cables.book.set(keys: 32)
        cables.clear()
        midi.hide(midi.connected!)
        #expect(midi.connected == nil && cables.heard.isEmpty && cables.released == [Cables.smallID] && midi.shown.map(\.name) == ["CA701 MIDI"])
        await cables.wait(3.2)
        #expect(midi.connected?.name == "CA701 MIDI" && cables.settings.keyCount == 88)
        cables.off(Cables.piano)
        cables.off(Cables.small)
        cables.on(Cables.small)
        await cables.wait(60)
        #expect(midi.connected == nil && cables.heard.isEmpty && midi.hidden.map(\.name) == ["SMK25Mini"])
        // Shown again it is as it was, and is taken, as none is connected.
        midi.show(midi.hidden[0])
        #expect(midi.connected?.name == "SMK25Mini" && cables.settings.keyCount == 32 && midi.shown.map(\.name) == ["CA701 MIDI", "SMK25Mini"] && midi.hidden.isEmpty)
    }

    /// The one that is played is not disturbed when another one is hidden or shown.
    @Test func anotherOneIsHidden() async {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.small, Cables.piano)
        cables.clear()
        midi.hide(midi.listed.last!)
        await cables.wait(60)
        #expect(midi.connected?.name == "CA701 MIDI" && cables.heard == [11] && midi.hidden.map(\.name) == ["SMK25Mini"])
        midi.show(midi.hidden[0])
        await cables.wait(60)
        #expect(midi.connected?.name == "CA701 MIDI" && cables.heard == [11] && midi.state(of: Cables.smallID) == "On")
    }

    /// Its cable is no way around it.
    @Test func hiddenItStaysSoOnItsCable() async {
        pair(Cables.small)
        midi.hide(midi.listed[0])
        cables.on(Cables.smallOnCable)
        await cables.wait(60)
        #expect(midi.connected == nil && midi.offered.isEmpty && midi.shown.isEmpty && midi.hidden.map(\.name) == ["SMK25Mini"])
    }

    /// No link by Bluetooth is asked for while it is hidden, and it is once it is shown.
    @Test func aHiddenOneIsNotLinked() {
        pair(Cables.small, Cables.piano)
        midi.hide(midi.listed.last!)
        cables.known = [Cables.Seen(Cables.piano), Cables.Seen(Cables.small)]
        midi.turned(.poweredOn) { [] }
        #expect(cables.linked == ["CA701 MIDI"])
        midi.show(midi.hidden[0])
        #expect(cables.linked == ["CA701 MIDI", "SMK25Mini"])
    }

    /// With all of them hidden the first page says where they are, and the app goes by 88 keys as without any.
    @Test func allAreHidden() {
        cables.on(Cables.small)
        pair(Cables.small)
        #expect(midi.told == nil && cables.settings.keyCount == 25)
        midi.hide(midi.connected!)
        #expect(midi.told == "Your keyboards are hidden: Settings › Sound and keyboard › Hidden keyboards." && !midi.isLooking && cables.settings.keyCount == 88)
        midi.select(midi.hidden[0])
        #expect(midi.connected?.name == "SMK25Mini" && midi.hidden.isEmpty && midi.told == nil)
    }

    // MARK: Seen for the first time

    /// Seen by Bluetooth, it is offered before Core MIDI has it, also without a name.
    @Test(arguments: [("SMK25Mini", "SMK25Mini"), (nil, "Bluetooth MIDI")] as [(String?, String)]) func seenByBluetooth(_ name: String?, _ shown: String) {
        midi.found(Cables.Seen(Cables.smallID, name))
        #expect(midi.offered == [Keyboard(id: Cables.smallID, name: shown, online: false)])
    }

    /// The name comes with the link: the paired one has it from then on, also where it is seen without one.
    @Test func itsNameComesLater() {
        midi.select(Keyboard(id: Cables.pianoID, name: "Bluetooth MIDI", online: false))
        cables.on(Cables.piano)
        #expect(midi.shown.map(\.name) == ["CA701 MIDI"] && midi.connected?.name == "CA701 MIDI")
        cables.off(Cables.piano)
        midi.found(Cables.Seen(Cables.pianoID, nil))
        #expect(midi.keyboards.map(\.name) == ["CA701 MIDI"])
    }

    /// The first page opens again: a new one that was switched off meanwhile is gone; one that is linked is not, and neither is a paired one.
    @Test func newOnesThatAreGone() {
        let small = Cables.Seen(Cables.small), other = Cables.Seen(Cables.otherID, "LPK25")
        other.link = .connected
        for one in [small, other] { midi.found(one) }
        midi.open(false)
        #expect(midi.offered.map(\.name) == ["LPK25", "SMK25Mini"])
        midi.open(true)
        #expect(midi.offered.map(\.name) == ["LPK25"])
    }

    // MARK: One keyboard, one name

    /// Switched off and on again and again, it is connected each time, and nothing new is seen on the way: as it goes it is listed for a moment without number and name.
    @Test func goingItIsNoNewOne() {
        cables.on(Cables.piano)
        pair(Cables.piano)
        var seen: Set<String> = []
        let going = Cables.Keys(name: "", ports: [(11, nil)])
        for _ in 0..<8 {
            cables.off(Cables.piano)
            cables.on(going)
            seen.formUnion(midi.keyboards.map(\.name))
            #expect(midi.connected == nil && midi.state(of: Cables.pianoID) == "Disconnected" && cables.heard.isEmpty)
            cables.off(going)
            cables.on(Cables.piano)
            seen.formUnion(midi.keyboards.map(\.name))
            #expect(midi.connected?.name == "CA701 MIDI" && cables.heard == [11])
        }
        #expect(seen == ["CA701 MIDI"] && midi.new.isEmpty)
    }

    /// Paired by Bluetooth and then on its cable, where it has another name and two ports, it is the same one. There both ways at once it is heard one way, and that one stays.
    @Test func onItsCable() {
        cables.on(Cables.small)
        pair(Cables.small)
        cables.on(Cables.smallOnCable)
        #expect(cables.heard == [21])
        #expect(midi.keyboards.count == 1)
        cables.off(Cables.small)
        #expect(cables.heard == [32, 31] && midi.connected?.name == "SMK25Mini" && midi.new.isEmpty && midi.shown.count == 1)
        cables.on(Cables.small)
        #expect(cables.heard == [32, 31] && midi.new.isEmpty)
    }

    /// Paired on its cable, it is not offered by Bluetooth, too. Off the cable it is.
    @Test func playedOnItsCableItIsNotOfferedByBluetooth() {
        cables.on(Cables.smallOnCable)
        midi.select(midi.offered[0])
        #expect(midi.connected?.name == "SINCO SMK25Mini")
        midi.found(Cables.Seen(Cables.small))
        #expect(midi.offered.isEmpty && midi.new.isEmpty)
        cables.off(Cables.smallOnCable)
        #expect(midi.offered.map(\.name) == ["SMK25Mini"])
    }

    /// Beside a paired one another one of that model is a new one: both on cables, or both by Bluetooth. So is one of another model.
    @Test(arguments: [
        (Cables.Keys(name: "Keystation 49", ports: [(41, "Keystation 49")], device: 40), Cables.Keys(name: "Keystation 49", ports: [(51, "Keystation 49")], device: 50)),
        (Cables.small, Cables.Keys(name: "SMK25Mini", uuid: Cables.otherID, ports: [(51, "SMK25Mini")], device: 50)),
        (Cables.Keys(name: "Keystation 49", ports: [(41, "Keystation 49")], device: 40), Cables.small),
    ]) func anotherOneBesideIt(_ own: Cables.Keys, _ other: Cables.Keys) {
        cables.on(own)
        midi.select(midi.offered[0])
        cables.on(other)
        #expect(midi.offered.map(\.name) == [other.name] && midi.connected?.name == own.name && cables.heard == [own.ports[0].ref])
    }

    /// Never paired, the small one can be paired either way.
    @Test func newBothWays() {
        cables.on(Cables.smallOnCable)
        midi.found(Cables.Seen(Cables.small))
        #expect(midi.offered.map(\.name) == ["SINCO SMK25Mini", "SMK25Mini"])
    }

    /// What an iPad lists beside them is no keyboard: the network without a computer at its other end, by its name on an iPad and on a Mac, the link to a Mac, and one that is offline. The user, 1 January 2027: "i'm not sure why "network session 1" is in the list".
    @Test(arguments: [
        Cables.Keys(name: "Network Session 1", ports: [(41, "Network Session 1")], device: 40, driver: "com.apple.AppleMIDINetworkDriver"),
        Cables.Keys(name: "Session 1", ports: [(41, "Session 1")], device: 40, driver: "com.apple.AppleMIDIRTPDriver"),
        Cables.Keys(name: "IDAM MIDI Host", ports: [(41, "IDAM MIDI Host")], device: 40, driver: "com.apple.AppleMIDIIDAMDriver"),
        Cables.Keys(name: "CA701 MIDI", uuid: Cables.pianoID, ports: [(41, "CA701 MIDI")], device: 40, isOffline: true),
    ]) func whatIsNoKeyboard(_ keys: Cables.Keys) {
        cables.on(keys)
        #expect(midi.keyboards.isEmpty && midi.isLooking)
    }

    /// With a computer at its other end the network is a keyboard, which has the name of the computer.
    @Test(arguments: ["com.apple.AppleMIDINetworkDriver", "com.apple.AppleMIDIRTPDriver"]) func throughTheNetwork(_ driver: String) {
        cables.host = "Studio"
        cables.on(Cables.Keys(name: "Session 1", ports: [(41, "Session 1")], device: 40, driver: driver))
        #expect(midi.offered.map(\.name) == ["Studio"])
        midi.select(midi.offered[0])
        #expect(midi.connected?.name == "Studio" && cables.heard == [41])
    }

    // MARK: Which one is taken

    /// The user, 31 December 2026: "it should automatically connect to a keyboard when it comes online if it's not already connected to a keyboard". The one that was used last has three seconds to come, too.
    @Test func whatComesOnIsConnected() async {
        await bothAreOff()
        cables.on(Cables.piano)
        await cables.wait(2.8)
        #expect(midi.connected == nil)
        await cables.wait(0.4)
        #expect(midi.connected?.name == "CA701 MIDI" && cables.heard == [11] && cables.settings.keyCount == 88)
        #expect(cables.released == [Cables.smallID], "the one before is not let go of")
        // Back again, the small one does not take over.
        cables.on(Cables.small)
        await cables.wait(60)
        #expect(midi.connected?.name == "CA701 MIDI" && midi.state(of: Cables.smallID) == "On")
    }

    /// "If two come online at the same time, it connects to the one that was previously used": also where that one takes two seconds longer.
    @Test func ofTwoItIsThePreviousOne() async {
        await bothAreOff()
        cables.on(Cables.piano)
        await cables.wait(2)
        cables.on(Cables.small)
        #expect(midi.connected?.name == "SMK25Mini")
        await cables.wait(60)
        #expect(midi.connected?.name == "SMK25Mini" && cables.settings.keyCount == 25)
    }

    /// The one that is tapped is off, and the piano is on: it is waited for as long as it takes, also after a question of the iPad was in front of the app. Until it comes the piano keeps its link.
    @Test func theChosenOneIsWaitedFor() async {
        cables.on(Cables.piano)
        pair(Cables.small, Cables.piano)
        cables.clear()
        midi.tap(Paired(id: Cables.smallID, name: "SMK25Mini"))
        #expect(midi.connected == nil && cables.heard.isEmpty && midi.state(of: Cables.pianoID) == "On")
        for _ in 0..<2 {
            await cables.wait(600)
            midi.comeBack()
        }
        await cables.wait(600)
        #expect(midi.connected == nil && cables.released.isEmpty)
        cables.on(Cables.small)
        #expect(midi.connected?.name == "SMK25Mini" && cables.heard == [21] && cables.released == [Cables.pianoID])
    }

    /// The app was left and is opened an hour later: the chosen one has three seconds more, then the piano that is there is taken.
    @Test(arguments: [true, false]) func afterTheAppWasLeft(_ comes: Bool) async {
        cables.on(Cables.piano)
        pair(Cables.piano, Cables.small)
        midi.goAway()
        Clock.now += 3600
        midi.comeBack()
        #expect(midi.connected == nil)
        await cables.wait(2)
        if comes { cables.on(Cables.small) }
        await cables.wait(1.2)
        #expect(midi.connected?.name == (comes ? "SMK25Mini" : "CA701 MIDI"))
    }

    /// What was switched on while the app was not in front is there as it is opened.
    @Test func switchedOnMeanwhile() {
        cables.on(Cables.piano)
        pair(Cables.piano)
        cables.quietly(Cables.small)
        #expect(midi.offered.isEmpty)
        midi.comeBack()
        #expect(midi.offered.map(\.name) == ["SMK25Mini"])
    }

    /// Goes and comes back in the middle of a training: it is not connected meanwhile, then it is at once.
    @Test func itGoesAndComesBack() {
        cables.on(Cables.piano)
        pair(Cables.piano)
        cables.off(Cables.piano)
        #expect(midi.connected == nil && !midi.receives && !midi.isLooking)
        cables.on(Cables.piano)
        #expect(midi.connected?.name == "CA701 MIDI" && midi.receives)
    }

    /// Once connected, nothing is looked for again and again, and a page that shows the keyboards is not drawn anew for nothing.
    @Test func connectedItIsQuiet() async {
        cables.on(Cables.piano)
        pair(Cables.piano)
        await cables.wait(10)
        let asked = cables.asked, drawn = Drawn()
        withObservationTracking { _ = midi.keyboards } onChange: { drawn.anew = true }
        await cables.wait(600)
        #expect(cables.asked == asked)
        midi.refresh()
        #expect(!drawn.anew)
    }
    private final class Drawn: @unchecked Sendable { var anew = false }

    /// The one before is let go of once: on again beside the other one it stays on, whatever that one does.
    @Test func theOneBeforeIsLetGoOfOnce() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.piano, Cables.small)
        #expect(cables.released == [Cables.pianoID])
        cables.off(Cables.small)
        cables.on(Cables.small)
        #expect(midi.connected?.name == "SMK25Mini" && cables.released == [Cables.pianoID])
    }

    // MARK: Forgotten

    /// It is new again, and the other one that is there is taken.
    @Test func forgottenItIsNewAgain() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.piano, Cables.small)
        midi.forget(Cables.smallID)
        #expect(midi.offered.map(\.name) == ["SMK25Mini"] && midi.shown.map(\.name) == ["CA701 MIDI"] && cables.released.contains(Cables.smallID))
        #expect(midi.connected?.name == "CA701 MIDI" && cables.heard == [11])
    }

    /// Another one than that in use is forgotten: all goes on.
    @Test func anotherOneIsForgotten() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.piano, Cables.small)
        midi.silent = true
        cables.clear()
        midi.forget(Cables.pianoID)
        #expect(midi.connected?.name == "SMK25Mini" && cables.heard == [21] && cables.sent.isEmpty)
        #expect(midi.shown.map(\.name) == ["SMK25Mini"] && cables.released == [Cables.pianoID])
    }

    /// The chosen one that does not come is forgotten: what is there is taken after its three seconds.
    @Test func theAwaitedOneIsForgotten() async {
        cables.on(Cables.piano)
        pair(Cables.piano, Cables.small)
        midi.select(Keyboard(id: Cables.otherID, name: "LPK25", online: false))
        midi.forget(Cables.otherID)
        #expect(midi.connected == nil)
        await cables.wait(3.2)
        #expect(midi.connected?.name == "CA701 MIDI")
    }

    /// Forgotten and paired again at once, it keeps the new link.
    @Test func forgottenAndPairedAgain() {
        cables.on(Cables.piano)
        pair(Cables.piano)
        midi.forget(Cables.pianoID)
        #expect(midi.connected == nil && cables.released == [Cables.pianoID])
        midi.select(midi.offered[0])
        #expect(midi.connected?.name == "CA701 MIDI" && cables.released == [Cables.pianoID])
    }

    // MARK: Bluetooth

    private func known(_ all: Cables.Keys...) -> [Cables.Seen] {
        cables.known = all.map { Cables.Seen($0) }
        return cables.known
    }

    /// While none is connected every paired one is asked for its link, once: whichever is switched on comes. As one is there, the others are not waited for any more; when it goes, all are asked again.
    @Test func everyPairedOneIsAskedForItsLink() {
        let seen = known(Cables.piano, Cables.small)
        pair(Cables.piano, Cables.small)
        midi.select(Keyboard(id: "midi:41", name: "Keystation 49", online: false))
        #expect(cables.linked.isEmpty, "Bluetooth is not on yet")
        midi.turned(.poweredOn) { [] }
        midi.refresh()
        #expect(cables.linked == ["CA701 MIDI", "SMK25Mini"] && cables.unlinked.isEmpty)
        seen[0].link = .connected
        midi.tap(Paired(id: Cables.pianoID, name: "CA701 MIDI"))
        cables.on(Cables.piano)
        #expect(midi.connected?.name == "CA701 MIDI" && Set(cables.unlinked) == ["SMK25Mini", "CA701 MIDI"])
        midi.refresh()
        #expect(cables.linked.count == 2)
        cables.off(Cables.piano)
        #expect(cables.linked.dropFirst(2) == ["CA701 MIDI", "SMK25Mini"])
    }

    /// One that is on beside the one that is waited for needs no link: Core MIDI has it. One that is just let go of is asked again when that is over.
    @Test(arguments: [BluetoothLink.disconnected, .disconnecting]) func oneThatIsThereIsNotAsked(_ link: BluetoothLink) {
        let seen = known(Cables.piano, Cables.small)
        seen[1].link = link
        cables.on(Cables.piano)
        pair(Cables.piano, Cables.small)
        midi.turned(.poweredOn) { [] }
        #expect(cables.linked == (link == .disconnected ? ["SMK25Mini"] : []))
    }

    /// One that was found here is kept, also where the iPad does not know it from before: its link can be asked for again.
    @Test func oneThatWasFoundIsKept() {
        midi.turned(.poweredOn) { [] }
        cables.on(Cables.small)
        midi.found(Cables.Seen(Cables.piano))
        pair(Cables.piano, Cables.small)
        midi.open(true)
        let before = cables.linked.count
        cables.off(Cables.small)
        #expect(cables.linked.dropFirst(before) == ["CA701 MIDI"])
    }

    /// A link that breaks or does not come is asked for again after a second.
    @Test(arguments: [true, false]) func aLinkThatBreaks(_ came: Bool) async {
        let seen = known(Cables.piano)[0]
        pair(Cables.piano)
        midi.turned(.poweredOn) { [] }
        #expect(midi.state(of: Cables.pianoID) == "Disconnected")
        if came {
            midi.linkCame(seen)
            #expect(midi.state(of: Cables.pianoID) == "Connecting…")
        }
        seen.link = .disconnected
        if came { midi.linkWent(seen, nil) } else { midi.linkFailed(nil) }
        #expect(midi.state(of: Cables.pianoID) == "Disconnected" && cables.linked.count == 1)
        await cables.wait(1.1)
        #expect(cables.linked == ["CA701 MIDI", "CA701 MIDI"])
    }

    /// The link of another one that breaks is not that of the one that is coming.
    @Test func anotherLinkBreaks() {
        let seen = known(Cables.piano, Cables.small)
        pair(Cables.small, Cables.piano)
        midi.linkCame(seen[0])
        midi.linkWent(seen[1], nil)
        #expect(midi.state(of: Cables.pianoID) == "Connecting…")
    }

    /// The keyboards that the iPad is linked to already are there at once, and new ones are looked for.
    @Test func bluetoothComesOn() {
        midi.turned(.poweredOn) { [Cables.Seen(Cables.small)] }
        #expect(midi.offered.map(\.name) == ["SMK25Mini"] && cables.searches)
    }

    /// New ones are looked for while the first page is open.
    @Test func theSearch() {
        midi.open(true)
        #expect(!cables.searches, "Bluetooth is not on yet")
        midi.turned(.poweredOn) { [] }
        midi.open(false)
        #expect(!cables.searches)
        midi.open(true)
        #expect(cables.searches)
    }

    /// Without Bluetooth the page says so, as long as no keyboard is connected, and looks for none.
    @Test(arguments: [(Bluetooth.poweredOff, "Bluetooth is off."), (.unauthorized, "Bluetooth is not allowed: Settings › Apps › Piano Training › Bluetooth.")]) func withoutBluetooth(_ state: Bluetooth, _ words: String) {
        midi.turned(.poweredOn) { [] }
        #expect(midi.problem == nil && midi.told == nil && midi.isLooking)
        midi.linkCame(Cables.Seen(Cables.piano))
        midi.turned(state) { [Cables.Seen(Cables.small)] }
        #expect(midi.problem == words && midi.told == words && !midi.isLooking && midi.linked == nil && midi.offered.isEmpty)
        cables.on(Cables.smallOnCable)
        midi.select(midi.offered[0])
        #expect(midi.told == nil && !midi.isLooking)
    }

    // MARK: What is sent to it

    /// It goes to the keyboard in use, at its time, on the channel on which that one plays, or on another one.
    @Test func whatIsSent() async {
        cables.on(Cables.small, Cables.piano)
        pair(Cables.piano)
        midi.send([0x90, 60, 49], after: 0.5)
        await cables.play([0x90, 64, 80], [0x92, 62, 80], [0xB0, 64, 127])
        midi.send([0x80, 60, 64])
        midi.send([0x90, 77, 75], after: 0.1, channel: 9)
        #expect(cables.sent.map(\.message) == [[0x90, 60, 49], [0x82, 60, 64], [0x99, 77, 75]])
        #expect(cables.sent.map(\.at) == [1000.5, 1000, 1000.1] && Set(cables.sent.map(\.to)) == [111])
        midi.cancel()
        #expect(cables.dropped == [111])
    }

    /// One that takes no notes gets none, and neither does anyone where none is connected.
    @Test func whereNothingCanBeSent() {
        midi.send([0x90, 60, 49])
        midi.kawai.begin(voice: false)
        var silent = Cables.small
        silent.takesNotes = false
        cables.on(silent, Cables.piano)
        pair(Cables.small)
        #expect(midi.connected?.name == "SMK25Mini" && !midi.receives)
        midi.send([0x90, 60, 49])
        midi.kawai.begin(voice: false)
        #expect(cables.sent.isEmpty && cables.own.isEmpty)
    }

    /// A virtual keyboard has no device, only its name: beside others of that kind and a device of the same name it is the one that gets the notes.
    @Test func aVirtualOne() {
        let own = Cables.Keys(name: "Piano-A", ports: [(61, "Piano-A")])
        cables.on(Cables.Keys(name: "Piano-A", ports: [(41, "Piano-A")], device: 40), Cables.Keys(name: "Piano-B", ports: [(51, "Piano-B")]), own)
        midi.select(Keyboard(id: "midi:61", name: "Piano-A", online: true))
        midi.send([0x90, 60, 49])
        #expect(cables.sent.map(\.to) == [161])
    }

    /// The iPad plays the keys: the keyboard is silent, also the next one, and the one before gets its sound back.
    @Test func itsOwnSoundIsOff() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.piano)
        #expect(cables.sent.isEmpty)
        midi.silent = true
        midi.silent = true
        #expect(cables.sent.map(\.message) == [[0xB0, 122, 0]])
        midi.select(Keyboard(id: Cables.pianoID, name: "CA701 MIDI", online: true))
        #expect(cables.sent.count == 1, "chosen once more it sounds itself")
        cables.clear()
        midi.tap(Paired(id: Cables.smallID, name: "SMK25Mini"))
        #expect(cables.sent.map(\.message) == [[0xB0, 122, 127], [0xB0, 122, 0]] && cables.sent.map(\.to) == [111, 121])
        midi.silent = false
        #expect(cables.sent.last?.message == [0xB0, 122, 127] && cables.sent.last?.to == 121)
    }

    /// The app ended while the piano was silent. At its next connection it sounds again, once; another keyboard gets nothing.
    @Test func itsSoundComesBack() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.small, Cables.piano)
        midi.silent = true
        let next = Cables()
        for keys in [Cables.piano, Cables.small] { next.book.pair(keys.uuid!, keys.name) }
        let app = next.start()
        next.on(Cables.small)
        #expect(next.sent.isEmpty)
        next.on(Cables.piano)
        app.tap(Paired(id: Cables.pianoID, name: "CA701 MIDI"))
        #expect(next.sent.map(\.message) == [[0xB0, 122, 127]])
        next.off(Cables.piano)
        next.on(Cables.piano)
        #expect(next.sent.count == 1)
    }

    /// The piano is off as the iPad stops to play the keys: on again it sounds itself.
    @Test func switchedBackWhileItWasOff() {
        cables.on(Cables.piano)
        pair(Cables.piano)
        midi.silent = true
        cables.off(Cables.piano)
        midi.silent = false
        cables.clear()
        cables.on(Cables.piano)
        #expect(cables.sent.map(\.message) == [[0xB0, 122, 127]])
    }

    /// Forgotten while it was silent it sounds itself again.
    @Test func forgottenItSounds() {
        cables.on(Cables.piano)
        pair(Cables.piano)
        midi.silent = true
        midi.forget(Cables.pianoID)
        #expect(cables.sent.last?.message == [0xB0, 122, 127])
    }

    /// The metronome of a Kawai is wanted before the piano is there: it is asked for as it comes, and its answer is heard. As it goes, nothing of it is left.
    @Test func thePianosOwnMetronome() async {
        midi.kawai.begin(voice: false)
        cables.kawai = KawaiTests.Piano()
        cables.on(Cables.piano)
        pair(Cables.piano)
        #expect(cables.own == [KawaiTests.Piano.signIn])
        await cables.answer()
        #expect(midi.kawai.state == .signedIn)
        cables.off(Cables.piano)
        #expect(midi.kawai.state == .out)
    }

    /// The octave buttons were pressed on the keyboard before: of the next one the first key tells.
    @Test func theOctaveButtonsOfTheOneBefore() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.small)
        Room.moved = -12
        midi.tap(Paired(id: Cables.pianoID, name: "CA701 MIDI"))
        #expect(Room.moved == 0)
    }

    // MARK: Its settings

    /// With another keyboard its number of keys and its trainings come. Only then the first page looks anew at what comes next, and only few keys are measured.
    @Test func itsSettingsComeWithIt() {
        cables.on(Cables.piano, Cables.small)
        pair(Cables.piano)
        #expect(cables.settings.keyCount == 88 && cables.looks == 0 && cables.measured == 0)
        pair(Cables.small)
        #expect(cables.settings.keyCount == 25 && cables.settings.mostKeys == 88 && cables.looks == 1 && cables.measured == 1)
        cables.settings.practiceWithout = ["solo"]
        cables.book.keep(cables.settings)
        midi.tap(Paired(id: Cables.pianoID, name: "CA701 MIDI"))
        #expect(cables.settings.keyCount == 88 && cables.settings.practiceWithout == [] && cables.looks == 2 && cables.measured == 1)
    }

    /// They hold from the start of the app on, before the keyboard is there.
    @Test func fromTheStartOn() {
        let next = Cables()
        next.book.pair(Cables.smallID, "SMK25Mini")
        #expect(next.settings.keyCount == 88)
        let app = next.start()
        #expect(next.settings.keyCount == 25 && app.connected == nil && app.selectedID == Cables.smallID)
    }
}
