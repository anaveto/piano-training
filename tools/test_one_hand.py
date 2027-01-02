"""SKLEARN-PYTHON -I tools/test_one_hand.py: what sight-reading/one-hand.py writes behind a small made-up file of extracts. Needs numpy, as features.py and its neighbours do; the model is a made-up one that gives the number of notes in a beat.
The Associated Board has each hand read alone in its two easiest grades and both together from the third on (Piano Practical Grades 2027 & 2028): a hand alone is never harder than the page."""
import importlib.util, json, lzma, os, struct, sys, unittest

HERE = os.path.dirname(os.path.abspath(__file__)) + '/sight-reading'; sys.path.insert(0, HERE)
spec = importlib.util.spec_from_file_location('one_hand', HERE + '/one-hand.py'); one = importlib.util.module_from_spec(spec); spec.loader.exec_module(one)


class Notes:
    """A model for which more notes are harder."""
    def level(self, rows): return [row[0] for row in rows]


def note(step, octave, staff, long): return f'<note key="{12 * (octave + 1) + [0, 2, 4, 5, 7, 9, 11]["CDEFGAB".index(step)]}"><pitch><step>{step}</step><octave>{octave}</octave></pitch><duration>{long}</duration><voice>{staff}</voice><staff>{staff}</staff></note>'
def score(right, left):
    """A bar in 4/4 in C, its notes for the right and for the left hand."""
    bar = ''.join(note(*n, 1, 8 // len(right)) for n in right) + '<backup><duration>8</duration></backup>' + ''.join(note(*n, 2, 8 // len(left)) for n in left)
    return f'<score-partwise><part id="P1"><measure number="1"><attributes><divisions>2</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number="1"><sign>G</sign><line>2</line></clef><clef number="2"><sign>F</sign><line>4</line></clef></attributes>{bar}</measure></part></score-partwise>'
def file(*texts):
    block = lzma.compress('\n'.join(texts).encode()); rows = b''.join(struct.pack('<4H', 0, 1, 0, i) + bytes(20) for i in range(len(texts))); names = lzma.compress(json.dumps([dict(id='w', offset=16 + len(rows), length=len(block))]).encode())
    return b'SRB4' + struct.pack('<3I', len(texts), 16 + len(rows) + len(block), len(names)) + rows + block + names

EIGHT, FOUR, ONE = [(s, 5) for s in 'CDEFGFED'], [(s, 3) for s in 'CGEC'], [('C', 3)]


class Levels(unittest.TestCase):
    def levels(self, *texts): data = file(*texts); count, end, length = struct.unpack_from('<3I', data, 4); return one.levels(Notes(), one.each(data[16 + 28 * count:end]))
    def test_each_hand_has_the_level_of_its_own_notes_in_all_keys(self): self.assertEqual(list(self.levels(score(EIGHT, FOUR))), [50] * 15 + [25] * 15)
    def test_a_hand_with_fewer_than_four_notes_has_none(self): self.assertEqual(list(self.levels(score(EIGHT, ONE))), [50] * 15 + [0] * 15)
    def test_the_hands_are_not_changed_over_in_the_second_extract(self): self.assertEqual(list(self.levels(score(EIGHT, FOUR), score(FOUR, EIGHT)))[30:], [25] * 15 + [50] * 15)
    def test_what_was_written_before_is_taken_off_and_the_file_stays(self): data = file(score(EIGHT, FOUR)); self.assertEqual(one.without(data + one.MARK + b'abcdefgh'), data); self.assertEqual(one.without(data), data)


if __name__ == '__main__': unittest.main()
