"""What make-songs.py makes of the chord symbols of a whole tune.   python3 -I tools/test_make_songs.py [make-songs.py]"""
import importlib.util, json, lzma, os, sys, tempfile, unittest
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__)); SCRIPT = sys.argv.pop(1) if len(sys.argv) > 1 and sys.argv[1].endswith('.py') else os.path.join(HERE, 'sight-reading', 'make-songs.py')
spec = importlib.util.spec_from_file_location('songs', SCRIPT); songs = importlib.util.module_from_spec(spec); spec.loader.exec_module(songs)


def symbol(root, kind='major', offset=0):
    return f'<harmony><root><root-step>{root}</root-step></root><kind>{kind}</kind>' + (f'<offset>{offset}</offset>' if offset else '') + '</harmony>'


FOUR = ''.join(f'<note><pitch><step>{step}</step><octave>5</octave></pitch><duration>4</duration><type>quarter</type></note>' for step in 'EFGE')


def song(*bars, **entry):
    """The chords of each bar of the whole tune as the script writes them, [[tick, semitones above C, kind], ...], or None where it gives no whole tune. C major, 4/4, four divisions a quarter."""
    head = '<attributes><divisions>4</divisions><key><fifths>0</fifths><mode>major</mode></key><time><beats>4</beats><beat-type>4</beat-type></time></attributes>'
    with tempfile.TemporaryDirectory() as folder:
        score, listed, had, out = (os.path.join(folder, name) for name in ('tune.musicxml', 'list.json', 'had.leads', 'out.leads'))
        with open(score, 'w') as file: file.write('<score-partwise><part id="P1">' + ''.join(f'<measure number="{i}">{head if i == 1 else ""}{bar}</measure>' for i, bar in enumerate(bars, 1)) + '</part></score-partwise>')
        with open(listed, 'w') as file: json.dump([dict(id='tune', file=score) | entry], file)
        with lzma.open(had, 'w') as file: file.write(json.dumps([dict(id='tune', title='tune', minor=False, extracts=[dict(time=[4, 4], sharps=0, bars=[], level=1.0)])]).encode())
        said, sys.stdout = sys.stdout, open(os.devnull, 'w')
        try: songs.main(had, out, listed)
        finally: sys.stdout.close(); sys.stdout = said
        with lzma.open(out) as file: own = json.loads(file.read())[0].get('song')
    return own and [[[c[0], c[2], c[3]] for c in own['bars'][i]['c']] for i in own['order']]


class Whole(unittest.TestCase):
    def test_a_symbol_stands_where_its_offset_leads(self):
        self.assertEqual(song(symbol('C') + symbol('D', 'minor', 8) + FOUR, FOUR, symbol('G') + FOUR, FOUR), [[[0, 0, ''], [960, 2, 'm']], [], [[0, 7, '']], []])

    def test_a_tune_with_a_bar_without_a_chord_is_not_given_whole(self):
        self.assertIsNone(song(symbol('C') + FOUR, symbol('C', 'none') + FOUR, FOUR, FOUR))

    def test_two_chords_that_come_to_stand_on_one_beat_are_not_read_as_one(self):
        self.assertIsNone(song(symbol('C') + symbol('G', offset=1) + FOUR, FOUR, FOUR, FOUR))

    def test_a_symbol_just_before_the_bar_line_belongs_to_the_next_bar(self):
        self.assertEqual(song(symbol('C') + symbol('G', offset=14) + FOUR, FOUR, FOUR, FOUR), [[[0, 0, '']], [[0, 7, '']], [], []])

    def test_where_the_score_stops_giving_symbols_there_is_no_whole_tune(self):
        self.assertIsNone(song(symbol('C') + FOUR, *[FOUR] * 8))

    def test_a_symbol_that_stands_for_eight_bars_is_read(self):
        self.assertEqual(song(symbol('C') + FOUR, *[FOUR] * 7, symbol('G') + FOUR), [[[0, 0, '']]] + [[]] * 7 + [[[0, 7, '']]])

    def test_a_tune_that_another_source_gives_so_long_a_chord_is_given_whole(self):
        self.assertEqual(song(symbol('C') + FOUR, *[FOUR] * 11, hold=12), [[[0, 0, '']]] + [[]] * 11)


if __name__ == '__main__': unittest.main(warnings='ignore')
