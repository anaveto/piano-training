"""What make-leads.py reads of the chord symbols.   python3 -I tools/test_make_leads.py [make-leads.py]"""
import importlib.util, json, lzma, os, sys, tempfile, unittest
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); SCRIPT = sys.argv.pop(1) if len(sys.argv) > 1 and sys.argv[1].endswith('.py') else os.path.join(HERE, 'sight-reading', 'make-leads.py')


def module(path):
    spec = importlib.util.spec_from_file_location('leads', path); own = importlib.util.module_from_spec(spec); spec.loader.exec_module(own)
    return own


leads = module(SCRIPT)


def symbol(root, kind='major', offset=0, text=None, alter=0, drawn=False):
    return f'<harmony><root><root-step>{root}</root-step>' + (f'<root-alter>{alter}</root-alter>' if alter else '') + '</root><kind' + (f' text="{text}"' if text is not None else '') + (' use-symbols="yes"' if drawn else '') + f'>{kind}</kind>' \
        + (f'<offset>{offset}</offset>' if offset else '') + '</harmony>'


def note(step='E', length=4, octave=5):
    return f'<note><pitch><step>{step}</step><octave>{octave}</octave></pitch><duration>{length}</duration><type>{ {4: "whole", 2: "half", 1: "quarter"}[length]}</type></note>'


FOUR = note('E', 1) + note('F', 1) + note('G', 1) + note('E', 1)


def chords(*bars, **entry):
    """The chords of each part that the script makes of a score with these bars in C major in 4/4: [[[tick, semitones above C, kind], ...] for each bar]."""
    head = '<attributes><divisions>1</divisions><key><fifths>0</fifths><mode>major</mode></key><time><beats>4</beats><beat-type>4</beat-type></time></attributes>'
    with tempfile.TemporaryDirectory() as folder:
        # Beside it a tune that always gives a part: the levels are places among all parts.
        out, entries = os.path.join(folder, 'tune.leads'), []
        for name, own, more in (('tune', bars, entry), ('other', [symbol('C') + FOUR] * 4, {})):
            path = os.path.join(folder, name + '.musicxml'); entries.append(dict(file=path, id=name, title=name, by='', year=None, styles=[], licence='', minor=False) | {'from': ''} | more)
            with open(path, 'w') as file: file.write('<score-partwise><part id="P1">' + ''.join(f'<measure number="{i}">{head if i == 1 else ""}{bar}</measure>' for i, bar in enumerate(own, 1)) + '</part></score-partwise>')
        with open(os.path.join(folder, 'list.json'), 'w') as file: json.dump(entries, file)
        said, sys.stdout = sys.stdout, open(os.devnull, 'w')
        try: leads.main(os.path.join(folder, 'list.json'), out)
        finally: sys.stdout.close(); sys.stdout = said
        with lzma.open(out) as file: works = json.loads(file.read())
    return [[[[c[0], c[2], c[3]] for c in bar['c']] for bar in part['bars']] for work in works if work['id'] == 'tune' for part in work['extracts']]


C = [[0, 0, '']]


class Symbols(unittest.TestCase):
    def test_two_symbols_under_a_whole_note_stand_on_their_own_beats(self):
        self.assertEqual(chords(symbol('C') + symbol('D', 'minor', 2) + note(), FOUR, FOUR, FOUR), [[[[0, 0, ''], [960, 2, 'm']], [], [], []]])

    def test_a_symbol_written_behind_its_note_stands_where_its_offset_leads(self):
        self.assertEqual(chords(symbol('C') + note() + symbol('G', 'dominant', -1), FOUR, FOUR, FOUR), [[[[0, 0, ''], [1440, 7, '7']], [], [], []]])

    def test_a_part_with_a_bar_without_a_chord_is_left_out(self):
        for text in ('N.C.', 'NC', 'tacet', None):
            with self.subTest(text=text): self.assertEqual(chords(symbol('C') + FOUR, FOUR, symbol('C', 'none', text=text) + FOUR, FOUR), [])

    def test_no_chord_goes_on_into_the_next_part(self):
        self.assertEqual(chords(*[symbol('C') + FOUR] * 7, symbol('C', 'none', text='N.C.') + FOUR, *[FOUR] * 4, *[symbol('F') + FOUR] * 4), [])

    def test_a_stroke_or_an_empty_symbol_lets_the_chord_go_on(self):
        for text in ('%', '/', ''):
            with self.subTest(text=text): self.assertEqual(chords(symbol('C') + FOUR, symbol('C', 'none', text=text) + FOUR, FOUR, FOUR), [[C, [], [], []]])

    def test_where_the_score_stops_giving_symbols_no_part_is_made(self):
        self.assertEqual(chords(symbol('C') + FOUR, *[FOUR] * 23), [[C] + [[]] * 7])

    def test_a_symbol_that_stands_for_eight_bars_goes_on_into_the_next_part(self):
        self.assertEqual(chords(*[symbol('G') + FOUR] * 4, symbol('C') + FOUR, *[FOUR] * 7)[1], [C, [], [], []])

    def test_a_tune_that_another_source_gives_so_long_a_chord_keeps_it(self):
        self.assertEqual(chords(symbol('C') + FOUR, *[FOUR] * 15, hold=16), [[C] + [[]] * 7] * 2)

    def test_a_symbol_that_has_lost_its_kind_is_not_read_as_major(self):
        self.assertEqual(chords(symbol('C') + FOUR, symbol('D', '') + FOUR, FOUR, FOUR), [])

    def test_a_name_that_says_more_than_its_kind_is_not_read_as_a_triad(self):
        for kind, text in (('major', 'sus7'), ('major', '7/6'), ('minor', '-∆7'), ('augmented', '+(maj7)')):
            with self.subTest(kind=kind, text=text): self.assertEqual(chords(symbol('D', kind, text=text) + FOUR, FOUR, FOUR, FOUR), [])

    def test_a_triangle_alone_is_a_major_seventh(self):
        # MuseScore writes the sign behind the letter as a major chord without a name that is drawn with symbols; "C" is the same without that.
        self.assertEqual(chords(symbol('C', text='', drawn=True) + FOUR, symbol('C', text='') + FOUR, FOUR, FOUR), [[[[0, 0, 'maj7']], [[0, 0, '']], [], []]])

    def test_the_usual_names_of_triads_are_read(self):
        for kind, text, name in (('major', 'Maj', ''), ('minor', 'mi', 'm'), ('augmented', '+', 'aug')):
            with self.subTest(kind=kind, text=text): self.assertEqual(chords(symbol('D', kind, text=text) + FOUR, FOUR, FOUR, FOUR), [[[[0, 2, name]], [], [], []]])

    def test_two_symbols_that_have_lost_their_places_are_not_read_as_one(self):
        self.assertEqual(chords(symbol('C') + symbol('G', 'dominant') + note(), FOUR, FOUR, FOUR), [])

    def test_a_symbol_that_a_file_has_twice_is_one(self):
        self.assertEqual(chords(symbol('C') * 2 + symbol('F', offset=2) * 2 + note(), FOUR, FOUR, FOUR), [[[[0, 0, ''], [960, 5, '']], [], [], []]])

    def test_a_symbol_behind_the_last_note_has_lost_its_place(self):
        self.assertEqual(chords(symbol('C') + note() + symbol('G'), FOUR, FOUR, FOUR), [])

    def test_a_second_ending_goes_on_from_before_the_first(self):
        begin = lambda n: f'<barline location="left"><ending number="{n}" type="start"/></barline>'
        end = '<barline location="right"><ending number="1" type="stop"/><repeat direction="backward"/></barline>'
        self.assertEqual(chords(*[symbol('C') + FOUR] * 4, begin(1) + symbol('G') + FOUR + end, begin(2) + FOUR, FOUR, FOUR, FOUR)[-1], [C, [], [], []])


if __name__ == '__main__': unittest.main(warnings='ignore')
