#!/usr/bin/python3 -I
"""python3 -I tools/test_passages.py: what make-piece-passages.py and make-song-passages.py ask about small made-up pieces. What is right comes from the sources of the rules:
https://en.wikipedia.org/wiki/Fugue (the answer), https://en.wikipedia.org/wiki/Suspended_chord, https://en.wikipedia.org/wiki/Tone_cluster, https://viva.pressbooks.pub/openmusictheory/chapter/tonicization/."""
import importlib.util, json, lzma, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__)); WHITE = [0, 2, 4, 5, 7, 9, 11]
def note(on, length, name, staff=0, voice=1):
    """'F#4' as the lists of read-pieces.py have it."""
    step = 'CDEFGAB'.index(name[0]) + 7 * int(name[-1]); return [on, length, 12 * (step // 7 + 1) + WHITE[step % 7] + {'#': 1, 'b': -1}.get(name[1], 0), step, staff, voice, 0]
def piece(title, composer, *bars): return dict(id='Own/' + title, title=title, composer=composer, bars=[dict(ticks=1920, time=[4, 4], sharps=0, marks=[], words=[], notes=notes) for notes in bars])
def chord(names, on=0, length=960): return [note(on, length, n) for n in names.split()]
def line(names, staff=0, voice=1): return [note(240 * i, 240, n, staff, voice) for i, n in enumerate(names.split())]
def made(*pieces):
    """What the script writes about these pieces, by kind."""
    with tempfile.TemporaryDirectory() as top:
        def put(name, data, how=open):
            with how(os.path.join(top, name), 'wt') as file: file.write(data)
        # Labels of experts are not needed for fugues and new harmony.
        put('harmony.py', "import re\nR = re.compile('x')\n"); put('match.py', 'chord = inside = note = degree = NUM = None\n'); put('scores.py', 'APP = files = scores = texts = None\n'); put('notes.py', 'notes = None\n')
        put('match.json', '{}'); put('pieces.json.xz', json.dumps(pieces), lzma.open)
        subprocess.run([sys.executable, os.path.join(HERE, 'make-piece-passages.py'), top, top + '/pieces.json.xz', top + '/match.json', top + '/out'], check=True, capture_output=True, env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
        with lzma.open(top + '/out') as file: return json.loads(file.read())
spec = importlib.util.spec_from_file_location('songs', os.path.join(HERE, 'make-song-passages.py')); songs = importlib.util.module_from_spec(spec); spec.loader.exec_module(songs)

class Fugues(unittest.TestCase):
    SUBJECT = 'D4 A4 G4 F4 E4 D4 E4 F4'
    def asked(self, *bars): return [(r[0].split('#')[1], r[3], r[5]) for r in made(piece('Fugue in D minor', 'Someone', *bars)).get('subject', [])]
    def test_an_answer_that_begins_a_fourth_higher_and_goes_on_a_fifth_higher_begins_a_fourth_higher(self):
        self.assertEqual(self.asked(line(self.SUBJECT), line('G4 E5 D5 C5 B4 A4 B4 C5', voice=2), [], []), [('0-4', 1920, 'fourth-up')])
    def test_an_answer_that_changes_half_way_is_the_second_voice_and_not_the_exact_one_after_it(self):
        self.assertEqual(self.asked(line(self.SUBJECT), line('G4 D5 C5 B4 B4 A4 B4 C5', voice=2), [], line('D3 A3 G3 F3 E3 D3 E3 F3', 1), [], []), [('0-4', 1920, 'fourth-up')])
    def test_a_second_voice_an_octave_lower(self):
        self.assertEqual(self.asked(line(self.SUBJECT), line('D3 A3 G3 F3 E3 D3 E3 F3', 1), [], []), [('0-4', 1920, 'octave-down')])
    def test_no_question_where_the_tune_comes_back_a_second_higher(self):
        self.assertEqual(self.asked(line(self.SUBJECT), line('E4 B4 A4 G4 F4 E4 F4 G4', voice=2), [], []), [])

class NewHarmony(unittest.TestCase):
    def kinds(self, first, title='Study', composer='Someone'): return [(r[5], r[3], r[4]) for r in made(piece(title, composer, first, [], [], [])).get('modern', [])]
    def test_fourths_that_stay_are_asked(self): self.assertEqual(self.kinds(chord('D#3 G#3 C#4 F#4')), [('fourths', 0, 960)])
    def test_a_fourth_that_falls_to_the_third_is_a_suspension(self): self.assertEqual(self.kinds(chord('C#3 F#3 B3 E4 F#4') + chord('C#3 F#3 A#3 E4 F#4', 960)), [])
    def test_it_falls_over_a_bass_beside_the_chord_too(self): self.assertEqual(self.kinds(chord('Gb3 C4 F4 Bb4 Eb5') + chord('F3 C4 F4 A4', 960)), [])
    def test_fourths_stay_when_the_root_changes_first(self): self.assertEqual(self.kinds(chord('D#3 G#3 C#4 F#4', 0, 480) + chord('A2', 480, 480) + chord('G#2 B3', 960)), [('fourths', 0, 480)])
    def test_three_neighbours_are_a_cluster(self): self.assertEqual(self.kinds(chord('C4 D4 E4')), [('cluster', 0, 960)])
    def test_a_triad_with_one_more_note_is_none(self): self.assertEqual(self.kinds(chord('C4 D4 E4 G4')), [])
    def test_a_seventh_chord_with_one_more_note_is_none(self): self.assertEqual(self.kinds(chord('C3 Bb3 C4 D4 E4 G4')), [])
    def test_a_cluster_inside_a_bar_of_whole_steps_is_asked_as_the_scale_only(self): self.assertEqual(self.kinds(line('C4 D4 E4 F#4') + chord('G#4 A#4 C5', 960)), [('wholetone', 0, 1920)])
    def test_works_from_before_1901_are_left_out(self):
        for composer, title, asked in (('Alexander Scriabin', 'Prelude, Op. 11 No. 14', False), ('Alexander Scriabin', 'Fantasy, Op. 28', False), ('Alexander Scriabin', 'Sonata No. 4, Op. 30', True), ('Alexander Scriabin', 'Nocturne, WoO 3', False), ('Claude Debussy', 'Arabesque L. 66 No. 1', False),
                                       ('Claude Debussy', 'Sarabande, L 95 No. 2', False), ('Claude Debussy', 'Pagodes, L 100 No. 1', True), ('Claude Debussy', 'Clair de Lune (easy)', False), ('Edward Elgar', "Salut d'Amour, Op. 12", False), ('Sergei Rachmaninoff', 'Prelude, Op. 32 No. 5', True), ('Mily Balakirev', 'Islamey, Op. 18', False)):
            with self.subTest(title): self.assertEqual(self.kinds(chord('C4 D4 E4'), title, composer), [('cluster', 0, 960)] if asked else [])

class Dominants(unittest.TestCase):
    """A chord is letter, half steps above the tonic, type."""
    def test_a_dominant_is_named_by_the_chord_that_comes(self):
        D, D7, G, F, A, Dm, E, Am = (1, 2, ''), (1, 2, '7'), (4, 7, ''), (3, 5, ''), (5, 9, ''), (1, 2, 'm'), (2, 4, ''), (5, 9, 'm')
        for chord_, rest, minor, name in ((D, [G], 0, 'V/V'), (D, [F], 0, None), (D, [D7, G], 0, 'V/V'), (D, [], 0, None), (D7, [G], 0, 'V7/V'), (D7, [F], 0, None), (A, [Dm], 0, 'V/ii'), (A, [F], 0, None), (E, [Am], 0, 'V/vi'), (E, [F], 0, None), (D7, [G], 1, 'V7/V'), (D7, [F], 1, None),
                                          ((0, 1, 'dim7'), [Dm], 0, 'vii°7/ii'), ((0, 1, 'dim7'), [G], 0, None), (G, [F], 0, 'V'), ((0, 0, '7'), [F], 0, 'V7/IV'), ((0, 0, '7'), [G], 0, 'I7')):
            with self.subTest(chord=chord_, then=rest, minor=minor): self.assertEqual(songs.named(chord_, rest, minor), name)

class Goals(unittest.TestCase):
    """viva.pressbooks.pub/openmusictheory/chapter/roman-numerals: large numerals are major chords, small ones minor. iii in C major is E minor, V of G minor is D major."""
    def test_only_the_chord_that_is_named_is_a_goal(self):
        for name, type_, right in (('iii', 'm', True), ('iii', '', False), ('vi', 'm7', True), ('IV', 'maj7', True), ('IV', 'm', False), ('V', 'm', False), ('♭VII', '', True), ('♭VII', 'm7', False), ('i', 'm6', True), ('I', '6', True)):
            with self.subTest(name + ' ' + type_): self.assertEqual(songs.reaches(name, type_), right)

if __name__ == '__main__': unittest.main()
