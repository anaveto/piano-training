import Foundation

/// How the note editor is used: every button and every gesture, in the order in which they stand on its page. Its info button shows this.
/// The checks look up each button of SheetEditor.swift here, so that none is left out.
enum EditorWays {
    struct Way: Hashable { let name: String, text: String; init(_ name: String, _ text: String) { (self.name, self.text) = (name, text) } }

    static let all: [(title: String, ways: [Way])] = [
        ("With a finger", [
            Way("Tap a note", "Chooses it. A second tap chooses its whole chord. A tap on the picture chooses the note there."),
            Way("Tap a bar", "Anywhere beside its notes, or its number: chooses the bar. A tap on another bar chooses that one instead, a tap on the chosen one none."),
            Way("Rest your finger, then draw", "On a chosen bar: all bars up to where you let go. On a note: all notes up to there, over bar lines and lines."),
            Way("The two handles", "They stand at the ends of the chosen bars. Draw one to change where they begin or end."),
            Way("Rest your finger on a second note", "Chooses all notes from the one that was chosen up to this one."),
            Way("Draw sideways from a chosen note", "Chooses all notes up to where your finger stands, to the left or to the right, over bar lines and rows. The first and the last chosen note can be drawn again."),
            Way("Draw a chosen note up or down", "Another height. How your finger begins decides it: a way that began sideways never moves a note."),
            Way("Draw two fingers apart", "The page gets larger, until the head of a note is as large as a button; together, smaller again. At every size all gestures stay as they are."),
            Way("Move your finger at once", "The page scrolls. It changes and chooses nothing."),
        ]),
        ("At the top", [
            Way("Cancel", "Leaves the page. The app asks before it drops what you changed."),
            Way("Undo", "Takes back the last step; each tap is one step. What is chosen stays, and the page says what came back."),
            Way("Redo", "Makes it again."),
            Way("What the signs mean", "This page."),
            Way("Picture above the notes", "The picture stands above its notes. The iPad keeps one choice for upright and one for on its side."),
            Way("Picture beside the notes", "The picture stands to the left of its notes."),
            Way("The piece's name", "What the app read or found on the page. A tap offers the other pieces that it may be."),
            Way("Another name", "Opens the page for the title and the composer."),
            Way("Title, key, metre", "The name and the composer, the tempo, the key and the metre, from the chosen bar on or for all of it."),
            Way("Listen", "Plays the piece as it stands now, from its beginning, with ornaments, repeats and changes of tempo."),
            Way("Stop", "Ends it."),
            Way("Done", "Keeps the piece as it stands now. Corrections can be made later as well."),
        ]),
        ("What the app changed by itself", [
            Way("Fix clear reading errors automatically", NoteSign.fixing.text),
            Way("Take back", "The place is again as it was read."),
            Way("Make it again", "The app's change once more."),
            Way("Correct it", "Where the app was not sure: takes its proposal."),
            Way("It is right", "Where the app was not sure: it stays as it was read, and the mark goes."),
            Way("Next change", "Goes to the next change that the app made, and shows its place."),
            Way("What it does", "Explains the switch."),
        ]),
        ("Above the signs", [
            Way("The names with a cross", "What stands at the chosen notes or bars: slurs, ties, fingers, words, repeats. A tap takes that one thing away, also one of two slurs."),
            Way("Make it fit", "For a red bar, whose notes do not add up: tries the lengths that are the most likely, and says what it changed."),
            Way("From here to…", "Then tap the last note, before or after the chosen one, or go there with the arrows: all notes between are chosen as well. With bars the same."),
            Way("All like this", "Chooses every place in the piece with the same notes in length and direction, in the same hand. The next sign goes to all of them."),
            Way("Stroke at all small notes", "On: every small note of the piece has a stroke through its stem and is played as short as possible. Off: none has it."),
            Way("Add single notes", "On: each tap adds only that note to those that are chosen, or takes it out again."),
            Way("Group of 12", "The chosen notes as one group, with their number. Others stand under “Groups”."),
            Way("Hands", "Both, right or left: the hand whose notes are meant when bars are chosen."),
            Way("Next bar to look at", "Goes to the next bar that is red or yellow."),
        ]),
        ("What is chosen moves only with these", [
            Way("Note, Beat, Bar with ← and →", "One note, one beat or one bar on in the same hand. Hold a button down to go on."),
            Way("Note with ↑ and ↓", "The next note above or below at the same time, in the chord, in another voice or in the other hand."),
            Way("Hand with ↑ and ↓", "The right hand or the left one; from the lower one on to the next row."),
            Way("Row with ↑ and ↓", "The same hand in the row above or below."),
        ]),
        ("In every group", [
            Way("A sign", "The first tap puts it at what is chosen, the next one takes it away. It is blue where it stands already. A slur, louder, softer, the pedal and its line ask for the note where they end."),
            Way("Delete", "Takes the chosen notes out; the bar gets shorter by them. For a rest in their place there is “Rest”. Chosen bars of both hands are taken out. What stands there now is chosen."),
            Way("Repeat these bars", "Repeat signs before the first and after the last chosen bar, or both away. At the beginning of a movement the first one is left out, as in print."),
        ]),
        ("Notes", [
            Way("Whole", "The length of the chosen notes: four beats of a quarter."), Way("Half", "Two quarters."), Way("Quarter", "One quarter."), Way("Eighth", "Half a quarter."), Way("Sixteenth", "A quarter of a quarter."), Way("Thirty-second", "An eighth of a quarter."), Way("Sixty-fourth", "Half a thirty-second."), Way("128th", "Half a sixty-fourth."),
            Way("Dot", "Half as long again."), Way("Two dots", "Half and a quarter as long again."),
            Way("Rest", "A rest of the same length in place of the note."),
            Way("Higher", "One step up."), Way("Lower", "One step down."), Way("Octave higher", "The notes themselves an octave up. For a line over them take 8va."), Way("Octave lower", "The notes themselves an octave down."),
            Way("Earlier", "One place to the left, before the note or rest that stands there."), Way("Later", "One place to the right."),
            Way("Note after it", "Another note of the same length after the chosen one."),
            Way("Note above it", "Another note in the same chord."),
            Way("Other hand", "The note is written on the other staff; the same hand plays it."),
        ]),
        ("Groups", [
            Way("Group", "The chosen notes as one group: triplets, five, twelve, any number. The groups that they had go. Of one chosen note: its whole group, or as many notes after it as are needed."),
            Way("The numbers beside it", "Groups of that number: twelve chosen notes become four groups of 3. The number that is lit takes the group away."),
            Way("Other numbers", "Type any number, such as 22; with a second one, in the time of how many: 22 : 16."),
            Way("In the time of", "Worked out from the notes and what the bar has room for. The minus and the plus change it. 8 in the time of 8 only shows the number."),
            Way("Bracket", "With one or without. Usually notes under one beam have only the number, and all others a bracket."),
            Way("Over a bar line", "Choose the notes on both sides of it, then the number: one group with one bracket goes over the line."),
            Way("Group in the group", "For the next group: it stands inside of the one that is there, or around it, and both keep their numbers."),
            Way("No group", "Plain notes again. Of two groups, one in the other, the inner one goes first."),
        ]),
        ("Fingers", [
            Way("The numbers 1 to 5", "The finger for the chosen note, in place of the one that it has. Of several chosen notes one after the other, from the first one and from the lowest of a chord."),
            Way("2–1", "A change on the same key, in one tap: the note is struck with 2, then 1 takes it over."),
            Way("Other fingers", "Type any others as they stand on the page: 3-2-1, or 2+1 for both at once on one key. For one finger on two keys, choose both and tap it for each."),
            Way("No finger", "Takes the number away."),
        ]),
        ("Words", [
            Way("Words of your own", "Type any words, as they stand on the page. The ones beside it are the most frequent in real scores."),
            Way("Write", "Puts what you typed at the chosen place; with nothing typed, the words there go."),
        ]),
        ("Bars", [
            Way("Delete the bar", "Takes the chosen bars out."),
            Way("The piece begins here", "Takes out every bar before the chosen one."),
            Way("The piece ends here", "Takes out every bar after it."),
            Way("Add a bar after it", "An empty bar."),
            Way("Add another voice for the right hand", "For notes that sound beside the others in the same hand, with lengths of their own."),
            Way("Add another voice for the left hand", "The same for the left hand."),
        ]),
        ("Keyboard", [
            Way("Keys change the note", "A key of the piano takes the place of the chosen note. Its length stays."),
            Way("Keys write on", "Each key is written as the next note, in the length that you chose."),
            Way("Play it in time", "Play with the metronome from the chosen bar on. The app writes down what you played, with its rhythm."),
            Way("A keyboard with letters", "1 to 5 are fingers, 2 - 1 is a change of finger, 2 + 1 both at once. ← and → go by note, with ⌥ by beat, with ⌘ by bar; with ⇧ they choose up to there. ↑ and ↓ move the note; with ⌥ they go to the next note, with ⌘ to the other hand, with both to the next row. Each of them can be another key: “Keyboard shortcuts” in the settings."),
        ]),
    ]
    static let names = Set(all.flatMap { $0.ways.map(\.name) })
}
