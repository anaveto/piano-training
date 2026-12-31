# How the app judges

The app compares each key that is pressed with the written note: which key, when, how long, and in some trainings how loud. The numbers here are the first values. Most of them can be changed in the settings.

## Colors

- **Green:** right.
- **Yellow:** the right key, but not quite: a little early or late, too short, too long, or uneven.
- **Red:** wrong or missing.

The colors come for a whole bar at a time, once the next bar begins. A note is green up to 100 ms before or after its beat. A key belongs to a note up to 300 ms before or after it.

## Signs

Beside each yellow or red note stands a small sign that says why. A tap near it says it in words, with what was measured, such as "G late by 90 ms".

| Sign | Meaning |
| --- | --- |
| arrow to the left of a line | early |
| arrow to the right of a line | late |
| frame, partly filled | too short |
| block with a tail | too long |
| two equal bars | even, where it should swing |
| ♮ ♯ ♭ | played natural, sharp or flat |
| a letter, such as D or F♯ | this key was played in its place |
| ∅ | missed |
| rest, struck out | a key was still down in the rest |
| + | a key too many |
| ✕ | a wrong key that belongs to no single note |
| two note heads apart | the notes of a chord, or the hands, not together |
| *f* or *p* on a colored ground | louder or softer than its neighbors |
| pedal line with an arrow | the pedal came down too late, or up too early or too late |

Signs and colors can be switched off.

## How long a note is held

- **Short.** A note is short when it does not last clearly longer than the next shorter value: a quarter longer than an eighth, a half longer than a quarter. At 60 beats a minute a quarter is green from 0.58 to 1.4 seconds.
- **The same key again.** Before it, 0.4 seconds are free to lift the finger.
- **Long.** A note is long when it is held on for more than half of its length, a long note for more than half a second.
- **Staccato** is green up to three quarters of the length.
- **Tenuto** has to last for 60% of the length, whatever stands beside it.
- **Portato**, dots under a slur or a dot with a line, is green from a fifth of the length up to where the next note begins.
- **Fermata.** The beat waits for the next key, for 5 seconds at most. The note before it may be held as long as one likes.
- This holds from 10 to 300 beats a minute.
- **The pedal** can hold a note as well as the hand. What counts is the sound. In Scales and exercises the fingers have to hold it.

## Accents

How much louder the notes with an accent were than those beside them is told after the exercise, and changes no color: pianists play one accent in four no louder.

## Swing

Music that is marked "swing" is judged as swung, in Sight reading, Learn a piece and Lead sheets. Many lead sheets of jazz standards have no mark. There the style of the tune decides: swing, up-tempo and jazz waltz are swung; bossa nova, Latin, funk and tunes in even eighths are not. Ballads and some other tunes are played both ways: there even and swung eighths are both green. A mark in the score comes first, and "Swing" beside each tune, and at each piece in Pieces, turns it on or off.

- How much is expected follows the tempo: 2 to 1 up to 100 beats a minute, 61 to 39 at 180, nearly even at 300.
- In slow swing even eighths are yellow. Above 140 beats a minute even and swung ones are both green, because jazz pianists play so near to even there that no limit tells them apart.

## Rhythm

Each stroke is judged by its exact moment and against those around it. The app says how early or late it was.

## Scales and exercises

- Each note is compared with its neighbors. A note that is early, late, too loud or too soft is marked.
- After each exercise the app names what was uneven, such as "4th of 4 early by 18 ms" or "2 beats uneven", and where the notes were on the metronome as a whole.
- One beat that is slightly uneven counts as a mistake.
- Where one finger holds a key while the others play, the held notes also count by themselves: if they are let go too early, the exercise is not perfect, however good the rest is.

### Faster when perfect

"Get faster when perfect" finds the fastest tempo at which an exercise is clean, and moves it.

1. It begins slowly and takes the exercise through all chosen keys at one tempo, faster each time all of them are clean, until the first mistakes. That is the limit of the day.
2. Only the keys that had a mistake are then played alone, from slower back up to the tempo before the limit. Then the exercise is put away until the next day.
3. On the next days it is only these keys, until each is clean at the limit. Then all keys come back, to find the next one.
4. Each day begins at 60% of the limit of the day before. If the first tempo is too fast already, it falls step by step until it is perfect, and stays there for four more.

A mistake at a tempo that was clean on the day before ends the climb of the day, but it counts as a slip: the next day begins as if it had not happened. Six slips in a row in one key count as too fast.

The app keeps the fastest clean tempo.

### Where a tempo stops

A tempo is a limit, not too little practice, when four things hold:

- in the last 7 turns the fastest clean tempo rose by less than 3%. A turn is a day on which it was played; how many days lie between two turns does not matter;
- in 5 of these turns it went wrong at the same place;
- up to 85% of that tempo at least 85 of 100 times were clean;
- it is below 97% of the goal.

A rhythm comes in other bars each time. Its place is one in the beat, such as "a quarter of a beat after the beat", or one stroke of a pattern. It has to be there in more of the failed tries than chance gives: with two places in 3 of 4, with four in 5 of 8. In a progression the place is the way from one chord to the next, and a try is clean when the share that was right lets the tempo rise. Leaps are others each time, too: their place is how far the hand goes, and distances a half step apart count as one. Of four notes in every order it is the step between two of the five places under the hand, there or back, such as from the third to the fourth; the turns in which that step came count. Both count in all keys together.

Then the app plays no guess, but tries it out:

1. Each group of notes comes by itself, up to the first note of the next one, at 115% of the limit, twice at most. Where one or two groups fail, it is that place; if both hands play there, each comes alone, too. Where none fails, it is the way from one group to the next. Where more fail, no place is slower than the rest: then one thing is changed in all of it. The groups of a rhythm go to the next strong beat; many have the same place in them, and it stops there when two of three faults are at it. The same holds for leaps, each by itself, and for four notes, which have another order in each group. Of a progression each change of chords is one group.
2. The app names what stands there, such as a leap or the thumb going under, and shows another movement or other fingers for it.
3. Both ways are played in turns at 60, 100 and 115% of the limit, three times each. The new way stays when it was clean at least three times more.
4. On the next days the place comes by itself, until it was clean at 115% on two days. The whole stays at 85% of the limit meanwhile. After that it gets faster again.

After two changes that did not help it is left out for 14 turns: 14 days for a player who has it every day, 42 days for one who has it every third day. If it still stops there, the next change comes, and a rest after each one, until none is left: what else stands at the place, groups that go to the beat, the arm behind the finger, fingers without stretching. After that it comes once in seven turns, and when it stops again, a new trial looks for the place. What is changed in all of it goes the same way, with a rest after each change. The app hears the result, not the movement: it never says why something stops.

## Fingering

- The fingers that are told do not count, whatever they are. What counts is how the passage sounds: the right keys, in time, held for their length, as in Scales and exercises.
- One way is better than the other when it was clean twice more. When it is close, both come once more.
- In a check-up fingers that nobody would choose make a passage half right at most.

## Leaving notes out

A page is good when all of this holds. The numbers can be changed in the settings of the training.

- **The beat goes on:** a note that counts comes on 9 of 10 strong beats, and never do two of them in a row pass without one. The strong beats are 1 and 3 in 4/4, both beats in 6/8, and 1 in 2/4 and 3/4.
- **What counts is there:** 80% of the bass notes, the tune and the one more note of each chord together, and two of three bass notes.
- **Few wrong keys:** at most 1 in 20, and one slip is always allowed. A key is wrong when it is neither on the page at that beat nor in its chord.

These cost nothing: a gray note, played or not; a bass note or a note of the chord in another octave or with the other hand; one more note of the same chord; a note of a broken chord that comes on the beat already. How long a note is does not count. How loud it is counts only where the options of the training say so.

In free tempo there is no beat to keep. The app says what share of the notes that count was there, and which keys were wrong, but no page is good or bad.

## Playing with others

A try is good when all of this holds.

- **Together:** two notes that belong together are not far apart. This is the average distance over the whole piece, early or late alike. In strict tempo it may be 80 thousandths of a second in the first stage, 50 in the second and 30 in the third. Where the tempo is free it may be 100, 70 and 50. The setting "Distance allowed" makes this wider or closer.
- **Own notes in time:** 70% of the player's notes in the first stage, 80% in the second and 85% in the third.
- **Back in the next bar:** after a bar in which less than half was played, the next bar is there again. Stopping, repeating a note or going back costs more than a wrong note.
- **What the step asks for:** the entry on its beat, the softer sound under the singer, the slower bar where the player leads.

Two players are usually [30 to 50 thousandths of a second](https://www.frontiersin.org/articles/10.3389/fnhum.2013.00253) apart. A single wrong note costs nothing.

When the app follows, it takes up 70% of the distance at once and changes its tempo by a part of it, as the program [ACCompanion](https://github.com/CPJKU/accompanion) does. It also goes back a little to its own tempo, as a singer would. When the player stops, it waits up to six seconds and goes on from the place where the player goes on.

## Questions

In Notes and chords by ear, Playing by ear, Chord notation and Keys, intervals, analysis an answer is right or not. A single note by ear has to be found in its own octave. In the other questions by ear and in Keys, intervals, analysis any octave is right, unless the setting asks for the right one; a note that is read from the staff has to be played where it is written. In Chord notation a chord can be played with one hand or with both, in any position, unless the symbol names the lowest note. The app shows which kinds go wrong most often.

A whole tune by ear counts as right when it can be recognised and no part of it is missing. A changed note, another rhythm, another tempo or another way to play the chords is no mistake.

## Performing

A take is compared with the page as a whole after it is over. There is no beat. What is said of it comes in this order:

1. **Whether the end was reached,** or the end of the bars that were chosen.
2. **Stops:** more than 2 seconds longer than the music asks for. At a fermata, a rest and the end of a section it is 5 seconds.
3. **What came after a slip:** on with the next note, farther on, or back. From three chords on that come again or are left out it counts as going back or leaving out. A repeat may be played or not.
4. **How many of the notes came.** 90 of 100 are good.
5. **Whether the tempo held.** Playing slower is no mistake.

The app says it in words, without a grade, and it changes nothing in the other trainings. How well this works was measured with made-up playings of real pieces (`tools/check-perform.swift`).

## Your own verdict first

The player's own verdict can come before the app's, in every training or in some; it is off at first. Finding mistakes does not have it, as it asks for nothing else, nor has the trial of where a tempo stops.

- An exercise or answer then ends without a color or a word. The player says whether it was right, and if not, marks where: with a tap on the note, in Improvisation on the chord, in Playing with others on the bar, or with its key on the piano.
- Then the app shows its own verdict beside it, with its reasons and how many of the mistakes were found.
- In Playing with others a bar turns red if less than half of it was played, and yellow if a note was missing or the two were too far apart.
- Levels, tempo and Automatic practice go by the app's verdict. Where the two differ, the player can say “Mine is right”: the exercise or answer then counts as the player says, wrong where the marks are or right as a whole.

## What is not judged

In Improvisation the app says how much of a copy was right, whether an idea or a tune can still be recognised, and how many notes fit the chords. It gives no marks for taste.
