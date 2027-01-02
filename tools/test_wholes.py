#!/usr/bin/python3 -I
"""python3 -I tools/test_wholes.py: the rules of tools/sight-reading/make-wholes.py with made-up scores: which titles name a part, which tempo a piece gets and where it is written, what stops before its end, which of two editions
comes, and what stands in the file, byte by byte. A second, without the app and without scikit-learn."""
import base64, collections, importlib.util, json, lzma, os, pathlib, pickle, re, struct, sys, tempfile, unittest, unittest.mock
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, HERE + '/sight-reading']
spec = importlib.util.spec_from_file_location('make_wholes', HERE + '/sight-reading/make-wholes.py'); wholes = importlib.util.module_from_spec(spec); spec.loader.exec_module(wholes)
import extracts


def note(step, octave, length=4, staff=1, more=''): return f'<note><pitch><step>{step}</step><octave>{octave}</octave></pitch><duration>{length}</duration><voice>{staff}</voice><type>{ {4: "whole", 2: "half", 1: "quarter"}[length]}</type><staff>{staff}</staff>{more}</note>'
def sign(words='', tempo=None, number=None, hidden=False):
    shown = f'<words>{words}</words>' if words else ''; show = ' print-object="no"' if hidden else ''
    if number: shown += f'<metronome{show}><beat-unit>quarter</beat-unit><per-minute>{number}</per-minute></metronome>'
    return '<direction>' + (f'<direction-type>{shown}</direction-type>' if shown else '') + (f'<sound tempo="{tempo}"/>' if tempo else '') + '</direction>'
HEAD = '<attributes><divisions>1</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time>{}</attributes>'
TWO = HEAD.format('<staves>2</staves><clef number="1"><sign>G</sign><line>2</line></clef><clef number="2"><sign>F</sign><line>4</line></clef>')
def piano(*bars, start='', low='CGFGCGFG'):
    """A piece for two hands: for each bar one letter, the tune in whole notes over a bass."""
    return ''.join(f'<measure number="{i + 1}">{TWO + start if i == 0 else ""}{note(step, 5)}<backup><duration>4</duration></backup>{note(low[i % 8], 3, staff=2)}</measure>' for i, step in enumerate(bars))
def score(*parts): return '<score-partwise version="4.0"><part-list>' + ''.join(f'<score-part id="P{i}"><part-name>{name}</part-name></score-part>' for i, (name, _) in enumerate(parts)) + '</part-list>' + ''.join(f'<part id="P{i}">{bars}</part>' for i, (_, bars) in enumerate(parts)) + '</score-partwise>'


class Titles(unittest.TestCase):
    def test_a_title_that_names_a_part_is_no_whole(self):
        for title in ('Symphony No. 5 (4th Movement Excerpt)', 'Für Elise, bars 1-16', 'Nocturne mm. 1–20', 'CHAUTAUQUA (Chorus only)', 'I am so glad (Chorus)', 'The Tom Bombadil Song (Part 3)', 'Suite, HWV 430: 4. Air: Variation 2',
                      'A Hornepype (shortened)', 'Opening of the Moonlight Sonata', 'A Faust Symphony (inachieved transcription for piano)', 'Chorus from Hey Jude', 'Variations on a Theme of Corelli, op. 42: 3. Variation 2'):
            with self.subTest(title): self.assertTrue(wholes.is_part(title))

    def test_the_name_of_a_whole_piece_is_none_of_a_part(self):
        for title in ('Bridal Chorus', 'Hallelujah Chorus', "Theme From Schindler's List", 'Married Life (Theme from UP)', 'Swan Lake Theme', 'Mystery Incorporated Theme', 'Die Zauberflöte: Chorus of the Priests', 'The Balkan Princess: 8. Introduction to Act 2', 'Variations on a Theme of Corelli, Op. 42', "Fantasy on Themes from Mozart's Opera The Marriage of Figaro", 'Sonata no. 5: 1. Allegro', 'Introduction et Rondo', 'Partita No. 1', 'Waltz in A minor', 'Fragments in A-flat major'):
            with self.subTest(title): self.assertFalse(wholes.is_part(title))


class Tempo(unittest.TestCase):
    def test_a_word_has_the_tempo_of_the_table(self):
        for text, tempo in (('Allegro con brio', 144), ('Andante cantabile', 92), ('Adagio sostenuto', 71), ('PRESTISSIMO', 200), ('Sehr langsam', 71), ('Lebhaft', 172), ('Allegro ma non troppo', 114), ('Più lento', 52.5), ('2. Largo e mesto', 50)):
            with self.subTest(text): self.assertEqual(wholes.WORDS[wholes.word(text)], tempo)

    def test_other_words_say_no_tempo(self):
        for text in ('', 'dolce', 'Tempo I', 'a tempo', 'Allemande', 'Valentine', 'Greensleeves'):
            with self.subTest(text): self.assertIsNone(wholes.word(text))

    def read(self, *signs): return wholes.marked(wholes.marks(ET.fromstring(score(('Piano', piano('C', start=''.join(signs))))).find('part'), 0))

    def test_120_and_80_that_no_page_shows_are_no_mark(self):
        for tempo in (120, 80):
            with self.subTest(tempo): self.assertIsNone(self.read(sign(tempo=tempo))); self.assertIsNone(self.read(sign(tempo=tempo, number=tempo, hidden=True))); self.assertIsNone(self.read(sign('Andante', tempo=tempo)))

    def test_what_is_printed_or_set_by_a_person_is_the_tempo(self):
        self.assertEqual(self.read(sign(number=120)), 120); self.assertEqual(self.read(sign('Andante', tempo=66)), 66); self.assertEqual(self.read(sign(tempo=96)), 96)

    def test_what_a_program_sets_behind_a_word_is_no_mark(self): self.assertIsNone(self.read(sign('Allegro', tempo=144)))

    def bars(self, *bars): return wholes.marked(wholes.marks(ET.fromstring(score(('Piano', ''.join(f'<measure number="{i + 1}">{TWO if i == 0 else ""}{bar}</measure>' for i, bar in enumerate(bars))))).find('part'), 0))

    def test_a_tempo_behind_the_rests_of_an_upbeat_is_the_tempo_of_the_piece(self):
        rest = '<note><rest/><duration>2</duration><voice>1</voice><staff>1</staff></note>'; low = '<backup><duration>4</duration></backup>' + rest.replace('<staff>1', '<staff>2') + note('C', 3, 2, 2)
        self.assertEqual(self.bars(rest + sign(number=94) + note('D', 5, 2) + low, note('C', 5)), 94); self.assertEqual(self.bars(sign(tempo=120) + rest + sign(number=94) + note('D', 5, 2) + low, note('C', 5)), 94)
        self.assertEqual(self.bars(rest + sign('Gently', tempo=94) + note('D', 5, 2) + low, note('C', 5)), 94)

    def test_a_first_tempo_behind_the_first_notes_is_the_tempo_of_the_piece(self):
        self.assertEqual(self.bars(note('D', 5, 1), sign('Allegro', number=160) + note('C', 5)), 160); self.assertEqual(self.bars(note('D', 5, 1) + sign(tempo=94) + note('D', 5, 1), note('C', 5)), 94)

    def test_where_no_bar_says_a_tempo_what_stands_at_the_beginning_is_kept(self):
        part = ET.fromstring(score(('Piano', piano('C', 'D', start=sign('dolce') + sign(tempo=120))))).find('part'); self.assertEqual(wholes.marks(part, 0), dict(printed=None, behind=None, hidden=120, words='dolce'))

    def test_a_change_behind_the_first_notes_is_not_the_tempo_of_the_piece(self):
        self.assertIsNone(self.bars(note('D', 5, 2) + sign('rit.', tempo=50) + note('D', 5, 2), note('C', 5))); self.assertIsNone(self.bars(sign('Allegro') + note('D', 5, 2) + sign(tempo=50) + note('D', 5, 2), sign(tempo=70) + note('C', 5)))
        self.assertEqual(self.bars(sign(number=94) + note('D', 5, 2) + sign(tempo=50) + note('D', 5, 2), note('C', 5)), 94); self.assertIsNone(self.bars(note('C', 5), note('C', 5), sign(number=94) + note('C', 5)))

    def tempo(self, words='', name='', metre=(4, 4), title='', style='Folk'): return wholes.full(dict(marks=dict(printed=None, behind=None, hidden=None, words=words), name=name, beats=metre[0], unit=metre[1]), title, style, {('Folk', (4, 4)): 100, 'Folk': 90, None: 70})

    def test_without_a_mark_the_word_counts_then_the_title_then_the_pieces_of_its_kind(self):
        self.assertEqual(self.tempo('Andante', title='Allegro'), (92, 'word')); self.assertEqual(self.tempo(title='Sonata: 2. Presto'), (187, 'word'))
        self.assertEqual(self.tempo(), (100, 'median')); self.assertEqual(self.tempo(metre=(3, 4)), (90, 'median')); self.assertEqual(self.tempo(style='Opera'), (70, 'median'))

    def test_a_word_counts_quarters_and_halves_go_faster(self):
        for metre, tempo in (((6, 8), 144), ((3, 4), 144), ((2, 2), 180)):
            with self.subTest(metre): self.assertEqual(self.tempo('Allegro', metre=metre), (tempo, 'word'))

    def test_it_is_written_where_the_app_reads_it_and_no_page_shows_it(self):
        root = ET.fromstring(score(('Piano', piano(*'CDEF', start=sign('Andante', tempo=120))))); left = wholes.played_at(root, {0: 92})
        self.assertEqual(left, {}); self.assertEqual([s.get('tempo') for s in root.iter('sound')], ['92', '92']); self.assertEqual(len(list(root.iter('words'))) + len(list(root.iter('metronome'))), 1)

    def test_a_later_word_gets_its_tempo_where_it_stands(self):
        root = ET.fromstring(score(('Piano', piano(*'CDEF').replace('<measure number="3">', '<measure number="3">' + sign('Presto'))))); self.assertEqual(wholes.played_at(root, {2: 187}), {}); self.assertEqual([s.get('tempo') for s in root.findall('.//measure[@number="3"]/direction/sound')], ['187'])

    def inside(self, signs, seen=(), begin=60, bars=16):
        text = piano(*('CDEF' * 4)[:bars])
        for bar, own in signs.items(): text = text.replace(f'<measure number="{bar + 1}">', f'<measure number="{bar + 1}">' + own)
        return wholes.inside(ET.fromstring(score(('Piano', text))).find('part'), dict(first=0, bars=bars, unit=4, speeds=[[0, 80], *seen]), begin)

    def test_a_tempo_inside_that_no_page_shows_is_told_to_the_app(self): self.assertEqual(self.inside({0: sign(tempo=30), 5: sign(tempo=200), 11: sign(tempo=30)}, begin=30), {5: 200, 11: 30})
    def test_what_the_page_says_is_left_to_it(self): self.assertEqual(self.inside({5: sign('Presto', tempo=180)}, seen=[[5, 180]]), {})
    def test_a_word_alone_has_the_tempo_of_the_table_and_the_first_one_comes_back(self): self.assertEqual(self.inside({4: sign('Allegro'), 10: sign('Tempo I')}), {4: 144, 10: 60}); self.assertEqual(self.inside({4: sign('più allegro'), 8: sign('con moto')}), {})
    def test_a_tempo_from_the_middle_of_a_bar_holds_from_the_next(self):
        text = piano(*'CDEF' * 2).replace(f'<measure number="3">{note("E", 5)}', f'<measure number="3">{note("E", 5, 2)}{sign(tempo=200)}{note("E", 5, 2)}')
        self.assertEqual(wholes.inside(ET.fromstring(score(('Piano', text))).find('part'), dict(first=0, bars=8, unit=4, speeds=[[0, 80]]), 60), {3: 200})

    def test_a_slower_bar_or_two_are_no_other_tempo(self): self.assertEqual(self.inside({6: sign(tempo=40), 8: sign(tempo=60)}), {}); self.assertEqual(self.inside({6: sign(tempo=66)}), {})
    def test_after_a_slower_bar_that_the_page_shows_the_tempo_comes_back(self): self.assertEqual(self.inside({6: sign('rit.', tempo=40), 7: sign(tempo=60)}, seen=[[6, 40]]), {7: 60})

    def test_a_later_movement_without_words_has_no_place_for_it(self):
        root = ET.fromstring(score(('Piano', piano(*'CDEF')))); self.assertEqual(wholes.played_at(root, {2: 92}), {2: 92}); self.assertEqual(list(root.iter('sound')), [])
        root = ET.fromstring(score(('Piano', piano(*'CDEF').replace('<measure number="3">', '<measure number="3">' + sign(tempo=92))))); self.assertEqual(wholes.played_at(root, {2: 92}), {2: 92})


class Ends(unittest.TestCase):
    def test_more_empty_bars_than_music_say_that_it_was_never_finished(self): self.assertTrue(wholes.breaks_off(6, 49, False)); self.assertTrue(wholes.breaks_off(15, 17, False))
    def test_a_page_that_is_not_full_is_a_whole_piece(self): self.assertFalse(wholes.breaks_off(16, 16, False)); self.assertFalse(wholes.breaks_off(32, 0, False))
    def test_further_verses_for_the_singer_are_no_break(self): self.assertFalse(wholes.breaks_off(50, 147, True))

    def test_empty_bars_at_the_end_go_and_rests_inside_the_piece_stay(self):
        rest = '<measure><note><rest measure="yes"/><duration>4</duration></note>{}</measure>'; line = '<barline location="right"><bar-style>light-heavy</bar-style></barline>'
        root = ET.fromstring(score(('Piano', piano(*'CD') + rest.format('') * 7 + piano(*'C') + rest.format('') * 2 + rest.format(line)))); root.set('sung', '60:0:19200 62:19100:19300 64:19200:20000')
        self.assertEqual(wholes.trim(root, [1920 * i for i in range(13)]), 3); bars = root.find('part').findall('measure'); self.assertEqual([b.find('note/pitch') is not None for b in bars], [True] * 2 + [False] * 7 + [True]); self.assertEqual(bars[-1].findtext('barline/bar-style'), 'light-heavy')
        self.assertEqual(root.get('sung'), '60:0:19200 62:19100:19200'); self.assertEqual(wholes.trim(root), 0)



class Whole(unittest.TestCase):
    def made(self, xml, **how):
        with tempfile.NamedTemporaryFile('w', suffix='.musicxml') as f: f.write(xml); f.flush(); return wholes.whole(extracts.Score(f.name, **how))

    def test_of_a_song_the_piano_stays_with_the_tempo_of_the_page_and_the_singers_notes_beside_it(self):
        voice = f'<measure number="1">{HEAD.format("")}{sign("Andante", tempo=66)}{note("E", 4)}</measure><measure number="2">{note("G", 4, 2)}{sign("Presto", tempo=180)}{note("A", 4, 2)}</measure>'.replace('<staff>1</staff>', '')
        root = self.made(score(('Voice', voice), ('Piano', piano('C', 'D'))), sings=True)
        self.assertEqual(len(root.findall('part')), 1); self.assertEqual(root.get('sung'), '64:0:1920 67:1920:2880 69:2880:3840'); self.assertEqual([p.findtext('part-name') for p in root.iter('score-part')], ['Piano'])
        self.assertEqual([[e.tag for e in bar if e.tag in ('direction', 'forward', 'backup')] for bar in root.iter('measure')], [['direction', 'backup'], ['forward', 'direction', 'backup', 'backup']]); self.assertEqual([s.get('tempo') for s in root.iter('sound')], ['66', '180'])

    def test_three_staves_become_two_and_the_middle_one_goes_to_the_nearer_hand(self):
        three = TWO.replace('<staves>2', '<staves>3').replace('</clef></attributes>', '</clef><clef number="3"><sign>F</sign><line>4</line></clef></attributes>'); back = '<backup><duration>4</duration></backup>'
        bars = f'<measure number="1">{three}{note("C", 6)}{back}{note("G", 5, staff=2)}{back}{note("C", 2, staff=3)}</measure><measure number="2">{note("C", 6)}{back}{note("G", 2, staff=2)}{back}{note("C", 2, staff=3)}</measure>'
        root = self.made(score(('Piano', bars)), about='x', piece=dict(written='piano'))
        self.assertEqual([[n.findtext('staff') for n in bar.iter('note')] for bar in root.iter('measure')], [['1', '1', '2'], ['1', '2', '2']]); self.assertEqual(root.findtext('.//staves'), '2'); self.assertEqual([c.get('number') for c in root.iter('clef')], ['1', '2'])


    def test_finer_parts_of_a_quarter_than_the_app_reads_are_rounded_and_the_bar_stays_whole(self):
        three = ''.join(note('C', 5, 1).replace('<duration>1<', f'<duration>{n}<') for n in (155195340, 155195340, 155194440)); fine = re.sub(r'<(divisions|duration)>(\d)<', lambda m: f'<{m[1]}>{int(m[2]) * 465585120}<', f'<measure number="1">{TWO}{three}{note("D", 5, 1)}{note("D", 5, 2)}{note("E", 5, 2, more="<chord/>")}<backup><duration>4</duration></backup>{note("C", 3, staff=2)}</measure>')
        root = self.made(score(('Piano', fine))); self.assertEqual([e.text for e in root.iter('divisions')], ['720720']); self.assertEqual([int(e.text) for e in root.iter('duration')], [240240, 240241, 240239, 720720, 1441440, 1441440, 2882880, 2882880])

    def test_a_score_of_a_shelf_gets_lengths_that_the_app_reads_and_loses_its_empty_end(self):
        fine = re.sub(r'<(divisions|duration)>(\d)<', lambda m: f'<{m[1]}>{int(m[2]) * 2227680}<', score(('Piano', piano('C', 'D') + '<measure><note><rest/><duration>4</duration></note></measure>'))); data = lzma.compress(fine.encode())
        names = f'[{{"id": "7", "offset": 99, "length": {len(data)}}}]'.ljust(91)
        with tempfile.TemporaryDirectory() as shelf, unittest.mock.patch.object(sys, 'argv', ['', '', '', '', shelf]):
            pathlib.Path(shelf, 'Shelf.pieces').write_bytes(b'PCS1' + struct.pack('<I', len(names)) + names.encode() + data); root, gone = wholes.ready(dict(shelf='Shelf', entry='7'))
        self.assertEqual((gone, len(root.findall('part/measure')), {d.text for d in root.iter('divisions')}), (1, 2, {'720720'}))

    def test_moves_to_and_fro_that_are_too_far_become_one(self):
        far = lambda tag, length: f'<{tag}><duration>{length}</duration></{tag}>'; bars = piano('C', 'D')
        for moves in (far('backup', 9004) + far('forward', 9000), far('backup', 9004) + sign('dolce') + far('forward', 9000), far('forward', 9000) + far('backup', 9004)):
            with self.subTest(moves): self.assertEqual([(e.tag, e.findtext('duration')) for e in self.made(score(('Piano', bars.replace(far('backup', 4), moves, 1)))).iter() if e.tag in ('backup', 'forward')], [('backup', '4')] * 2)


class Mends(unittest.TestCase):
    """Known faults of a score, put right by the list of pieces."""
    def notes(self, xml, *mends): return [('+' if n.find('chord') is not None else '') + (''.join(n.find('pitch').itertext()) if n.find('pitch') is not None else 'rest') for n in wholes.mend(ET.fromstring(score(('Piano', xml))), mends).iter('note')]

    def test_a_note_that_nobody_can_mean_gets_its_pitch_or_two_or_is_a_rest(self):
        bars = piano('C', 'D').replace('<step>D</step><octave>5</octave>', '<step>C</step><octave>0</octave>')
        for to, out in (([['C', 1, 4], ['G', 0, 3]], ['C14', '+G3']), ([['E', 0, 4]], ['E4']), ([], ['rest'])):
            with self.subTest(to): self.assertEqual(self.notes(bars, dict(bar=1, key=12, to=to)), ['C5', 'C3', *out, 'G3'])

    def test_a_line_of_octaves_that_was_counted_twice_is_taken_back_where_it_stood(self):
        bar = f'<measure number="1">{TWO}{note("A", 7, 1)}{note("B", 7, 1)}{note("D", 8, 1, more="<chord/>")}{note("E", 8, 2)}<backup><duration>4</duration></backup>{note("B", 7, 1, staff=2) * 2}</measure>'
        self.assertEqual(self.notes(bar, dict(bar=0, staff=1, **{'from': 1, 'until': 2}, octaves=-2)), ['A7', 'B5', '+D6', 'E8', 'B7', 'B7'])

    def test_a_hand_that_the_file_lets_sound_two_octaves_lower_sounds_as_written(self):
        low = piano('C').replace('<staves>', '<transpose><chromatic>0</chromatic><octave-change>-2</octave-change></transpose><staves>'); root = ET.fromstring(score(('Piano', low)))
        self.assertEqual(len(list(root.iter('transpose'))), 1); self.assertEqual(list(wholes.mend(root, [dict(plain=True)]).iter('transpose')), [])


class Damaged(unittest.TestCase):
    """Movements that a broken conversion wrote again and again."""
    def why(self, *bars, unread=None, levels=[[3.]] * 15):
        rest = '<note><rest/><duration>4</duration><voice>1</voice><staff>1</staff></note>'; whole = ''.join(f'<measure number="{i + 1}">{TWO if i == 0 else ""}{note(b, 5) if b != "-" else rest}</measure>' for i, b in enumerate(bars))
        own = dict(two=False, bars=len(bars), notes=4, empty=0, sung=False, unread=unread or {}, windows=10, sharps=0, levels=levels, again=wholes.again(ET.fromstring(score(('Piano', whole))), 0, len(bars)))
        return wholes.unfit(dict(title='Minuet', style='Classical'), dict(whole='', low=False), own)

    def test_rests_of_many_bars_inside_a_piece_keep_nothing_out(self): self.assertIsNone(self.why(*'CDEF' + '-' * 30 + 'CDEC'))

    def test_a_few_bars_that_no_level_can_be_read_from_keep_a_movement_not_out(self):
        self.assertIsNone(self.why(*'CDEF', unread=collections.Counter({'note over the end': 4}))); self.assertEqual(self.why(*'CDEF', unread=collections.Counter({'note over the end': 6})), 'bars that do not read: note over the end')

    def test_a_piece_of_two_bars_is_whole_and_one_without_a_level_stays_out(self):
        self.assertIsNone(self.why(*'CD')); self.assertEqual(self.why(*'CD', levels=[[]] * 15), 'too few notes')

    def test_a_few_bars_that_come_again_without_end_are_a_damaged_file(self):
        self.assertEqual(self.why(*'GAB' + 'CDEFC' * 40), 'the same bars without end'); self.assertEqual(self.why(*'C' * 40), 'the same bars without end')

    def test_a_song_of_many_verses_and_a_bass_that_stays_are_whole_pieces(self):
        self.assertIsNone(self.why(*'CDEFGFEC' * 20)); self.assertIsNone(self.why(*('CCCD' * 4 + 'CCCF' * 4) * 3))


class Numbers(unittest.TestCase):
    def read(self, *own, first=4):
        bars = ''.join(f'<measure number="{n}">{TWO if i == 0 else ""}{note("C", 5, first if i == 0 else 4)}<backup><duration>{first if i == 0 else 4}</duration></backup>{note("C", 3, first if i == 0 else 4, staff=2)}</measure>' for i, n in enumerate(own))
        with tempfile.NamedTemporaryFile('w', suffix='.musicxml') as f: f.write(score(('Piano', bars))); f.flush(); return wholes.numbers(extracts.Score(f.name))

    def test_the_bar_of_an_extract_is_found_by_the_number_on_its_page(self):
        for own, first, places in (((1, 2, 3, 4), 4, [[1, 0]]), ((0, 1, 2, 3), 1, [[0, 0]]), ((1, 2, 3, 4), 1, [[1, 0]]), ((1, 2, 'X1', 3, 4), 4, [[1, 0], [3, 3]])):
            with self.subTest(own, first=first): self.assertEqual(self.read(*own, first=first), places)


class Doubles(unittest.TestCase):
    def chain(self, tune, sharps=0):
        root = ET.fromstring(score(('Piano', piano(*tune))))
        for n in root.iter('octave'): n.text = str(int(n.text) + sharps)
        return wholes.chain(root, 0, len(tune))

    def test_the_better_edition_stays_whatever_the_key(self): self.assertEqual(wholes.doubles([((4, 0), self.chain('CDEFGAB')), ((0, 0), self.chain('CDEFGAB', 1)), ((4, 1), self.chain('GGAACCD'))]), {0: 1})
    def test_a_part_of_a_longer_piece_is_another_one(self): self.assertEqual(wholes.doubles([((0, 0), self.chain('CDEFGABCEGCEGBDF')), ((1, 0), self.chain('CDEF'))]), {})
    def test_an_edition_with_other_notes_is_the_same_piece_where_it_is_as_long(self):
        ours = list(range(20))
        for name, other, gone in (('as long', [*range(7), *range(100, 113)], {1: 0}), ('a bar more', [*range(7), *range(100, 114)], {1: 0}), ('longer', [*range(7), *range(100, 116)], {}), ('little in common', [*range(5), *range(100, 115)], {})):
            with self.subTest(name): self.assertEqual(wholes.doubles([((0, 0), ours), ((1, 0), other)]), gone)
    def test_two_short_pieces_that_begin_alike_are_two(self): self.assertEqual(wholes.doubles([((0, 0), list(range(12))), ((1, 0), [*range(5), *range(100, 107)])]), {})
    def test_editions_go_by_their_source(self):
        said = ['DCML, Lausanne', 'https://github.com/OpenScore/Lieder', 'a free file by a user of MuseScore, compared with what 12 pianists play', 'https://musescore.com/score/1']
        self.assertEqual(sorted(said[::-1], key=wholes.edition), said)


    def places(self, bars, *rows, sure=True):
        root = ET.fromstring(score(('Piano', ''.join(f'<measure number="{number}">{TWO if i == 0 else ""}{note(step, 5)}<backup><duration>4</duration></backup>{note("C", 3, staff=2)}</measure>' for i, (number, step) in enumerate(bars)))))
        return wholes.places(root, [[1, 0]], [(line, bar, ET.fromstring(score(('Piano', piano(*tune, low='CCCC'))))) for line, bar, tune in rows], sure)

    def test_where_each_movement_counts_from_1_the_notes_say_which_bar_it_is(self):
        two = [(1, 'C'), (2, 'D'), (3, 'E'), (4, 'F'), (1, 'G'), (2, 'A'), (3, 'B'), (4, 'C')]
        self.assertEqual(self.places(two, (0, 1, 'CDEF'), (1, 2, 'ABC')), {1: 5}); self.assertEqual(self.places([(i + 1, n) for i, (_, n) in enumerate(two)], (0, 2, 'ABC')), {})
    def test_the_same_music_twice_goes_by_the_order_of_the_extracts(self): self.assertEqual(self.places([(1, 'C'), (2, 'D'), (1, 'C'), (2, 'D')], (0, 1, 'CD'), (1, 2, 'D'), (2, 1, 'CD')), {2: 2})
    def test_a_score_with_other_numbers_than_the_file_of_the_extracts_is_searched_whole(self): bars = [(i + 1, n) for i, n in enumerate('CDEFGAB')]; self.assertEqual(self.places(bars, (0, 2, 'FGA'), sure=False), {0: 3}); self.assertEqual(self.places(bars, (0, 4, 'FGA'), sure=False), {})
    def test_a_bar_without_a_number_is_found_by_its_notes(self): self.assertEqual(self.places([(1, 'C'), ('X1', 'D'), (2, 'E'), (3, 'F')], (0, 3, 'DEF')), {0: 1})


class Keys(unittest.TestCase):
    def test_a_window_in_another_key_has_the_signs_that_its_page_would_have(self):
        sharp = lambda step, octave, alter, length=1, more='': note(step, octave, length, more=more).replace('</step>', f'</step><alter>{alter}</alter>').replace('<note>', f'<note key="{12 * (octave + 1) + extracts.SEMITONES[step] + alter}">'); plain = lambda *a, **k: sharp(*a[:2], 0, *a[2:], **k)
        back = '<backup><duration>4</duration></backup>'; tie = '<tie type="{}"/>'.format
        bars = [plain('C', 5, 1) + sharp('F', 5, 1) + plain('F', 5, 1) + sharp('B', 4, -1) + back + plain('C', 3, 4), sharp('F', 5, 1, 2, tie('start')) + plain('B', 4, 2) + back + sharp('E', 3, -1, 4),
                '<attributes><key><fifths>-3</fifths></key></attributes>' + sharp('F', 5, 1, 2, tie('stop')) + plain('D', 5, 1) + plain('E', 5, 1) + back + sharp('A', 2, -1, 4),
                plain('F', 5, 1) + sharp('A', 5, -1, 1) + sharp('C', 5, 2, 2), plain('D', 5, 2) + sharp('G', 5, 1, 2) + back + plain('G', 5, 1) + plain('B', 4, 1)]
        root = ET.fromstring(score(('Piano', ''.join(f'<measure number="{i + 1}">{TWO if i == 0 else ""}{bar}</measure>' for i, bar in enumerate(bars))))); shape = wholes.Shape(root)
        for goal in range(-7, 8):
            shift = (7 * goal + 5) % 12 - 5
            with self.subTest(goal): self.assertEqual(shape.rows(goal, shift), wholes.features.bars(extracts.in_key(root, goal, shift)))


class Mode(unittest.TestCase):
    """Major or minor: the keys that somebody chose have to hold the piece."""
    def mode(self, low, by_notes, sharps=0, first=0, last=None, high='EEEE'): return wholes.is_minor(ET.fromstring(score(('Piano', piano(*high, low=low)))), first, last or len(high), sharps, by_notes)
    def test_a_piece_ends_on_its_keynote(self):
        for name, low, sharps, by_notes, minor in (('A minor', 'CCEA', 0, False, True), ('C major', 'AAEC', 0, True, False), ('E minor', 'GGBE', 1, False, True), ('D minor', 'FFAD', -1, False, True), ('F major', 'DDAF', -1, True, False)):
            with self.subTest(name): self.assertIs(self.mode(low, by_notes, sharps), minor)
    def test_a_last_chord_with_another_bass_is_still_that_of_its_keynote(self):
        self.assertIs(self.mode('AAEC', False, high='EEEA'), True); self.assertIs(self.mode('AAEC', True, high='EEEG'), False)
    def test_one_that_ends_on_another_note_goes_by_all_its_notes(self): self.assertEqual([self.mode('CCEG', True), self.mode('CCEG', False)], [True, False])
    def test_it_is_the_end_of_the_movement_and_not_of_the_score(self): self.assertIs(self.mode('CACC', False, last=2), True)
    def test_bars_of_rest_behind_the_end_say_nothing(self):
        root = ET.fromstring(score(('Piano', piano(*'EEEE', low='CCAC'))))
        for e in root.find('part').findall('measure')[3].findall('note'): e.remove(e.find('pitch')); ET.SubElement(e, 'rest')
        self.assertIs(wholes.is_minor(root, 0, 4, 0, False), True)


class Break(unittest.TestCase):
    def test_after_a_break_the_work_goes_on_behind_the_last_whole_line(self):
        line = lambda ident: base64.b64encode(pickle.dumps((ident, dict(missing='x')))) + b'\n'
        with tempfile.TemporaryDirectory() as folder:
            kept = pathlib.Path(folder, 'read.b64'); kept.write_bytes(line('a') + line('b')[:20]); found = wholes.read_all([dict(id='b'), dict(id='a')], folder); self.assertEqual(found, {1: dict(missing='x')}); self.assertEqual(kept.read_bytes(), line('a'))

    def test_a_file_of_what_is_read_so_far_leaves_the_line_that_is_being_written(self):
        with tempfile.TemporaryDirectory() as folder: kept = pathlib.Path(folder, 'read.b64'); kept.write_bytes(b'half a li'); wholes.read_all([dict(id='b', path='x')], folder, most=0); self.assertEqual(kept.read_bytes(), b'half a li')


class Order(unittest.TestCase):
    def read(self, **how):
        class Pool:
            def __init__(self, *_, **__): pass
            def __enter__(self): return self
            def __exit__(self, *_): pass
            def imap_unordered(self, what, jobs, chunksize): seen.extend(piece['id'] for _, piece in jobs); return []
        seen, was = [], wholes.Pool; wholes.Pool = Pool
        try:
            with tempfile.TemporaryDirectory() as folder: wholes.read_all([dict(id=i, path='x') for i in 'abcd'] + [dict(id='e', path='x', text='a'), dict(id='f')], folder, **how)
        finally: wholes.Pool = was
        return ''.join(seen)

    def test_those_of_the_order_are_read_first_and_the_others_as_they_stand(self): self.assertEqual(self.read(order=['c', 'x', 'b']), 'cbad'); self.assertEqual(self.read(), 'abcd')
    def test_no_more_are_read_than_was_said(self): self.assertEqual(self.read(order=['c', 'b'], most=2), 'cb'); self.assertEqual(self.read(most=0), '')


class File(unittest.TestCase):
    MOVEMENT = dict(first=8, bars=32, flags=0b101, swing=1, changes=True, metres=False, beats=3, unit=4, minor=True, reach=12, sharps=-2, right=[60, 84], left=[36, 59], levels=[[2.0]] * 5 + [[2.0] * 9 + [4.0]] + [[3.0]] * 8 + [None])

    def test_a_record_has_each_number_at_its_place(self):
        own = wholes.record(7, {}, self.MOVEMENT, (95.04, 61.26))
        self.assertEqual(len(own), 36); self.assertEqual(struct.unpack('<HHHHHH', own[:12]), (7, 8, 32, 0b1010000000000101, 950, 613)); self.assertEqual(list(own[12:20]), [3, 4, 25, 5, 60, 84, 36, 59])
        self.assertEqual(own[20], 0); self.assertEqual(list(own[21:]), [50] * 5 + [55] + [75] * 8 + [255])

    def test_the_hard_places_stand_beside_the_mean(self): self.assertEqual(wholes.record(0, {}, {**self.MOVEMENT, 'levels': [[2.0] * 8 + [4.0] * 2] * 15}, (1, 1))[20], 40)
    def test_a_note_that_no_piano_has_keeps_the_own_key_out_and_no_other(self):
        for hands in (dict(left=[20, 50]), dict(right=[60, 109])):
            with self.subTest(hands): own = wholes.record(0, {}, {**self.MOVEMENT, 'levels': [[2.0]] * 15, **hands}, (1, 1))[21:]; self.assertEqual([i for i, level in enumerate(own) if level == 255], [self.MOVEMENT['sharps'] + 7])
        self.assertNotIn(255, wholes.record(0, {}, {**self.MOVEMENT, 'levels': [[2.0]] * 15, 'left': [21, 50], 'right': [127, 0]}, (1, 1))[21:])

    def test_longer_than_the_number_can_say_is_its_largest(self): self.assertEqual(struct.unpack('<HH', wholes.record(0, {}, self.MOVEMENT, (9000, 6553.6))[8:12]), (65535, 65535))

    def test_the_file_reads_back(self):
        about = lambda i, **more: dict(id=i, title=i, composer='c', style='s', collection='k', kind='Solo', source='x', licence='l', path='/secret', **more); pieces = [about('a'), about('gone'), about('b', shelf='Own', entry='12'), about('ar', text='a')]
        mine = wholes.record(0, {}, self.MOVEMENT, (1, 1))
        with tempfile.TemporaryDirectory() as folder:
            wholes.pack(pieces, {0: [mine], 2: [mine, mine]}, {0: (lzma.compress(b'<score/>'), {}), 2: (None, {0: 92}), 3: (None, {})}, folder + '/T.wholes'); data = pathlib.Path(folder, 'T.wholes').read_bytes()
        count, at, length = struct.unpack('<III', data[4:16]); names = json.loads(lzma.decompress(data[at:at + length]))
        self.assertEqual((data[:4], count, at + length), (b'SRW1', 3, len(data))); self.assertEqual([struct.unpack('<H', data[16 + 36 * i:18 + 36 * i])[0] for i in range(3)], [0, 1, 1]); self.assertEqual([n['id'] for n in names], ['a', 'b', 'ar'])
        self.assertEqual([lzma.decompress(data[n['offset']:n['offset'] + n['length']]) if n['length'] else None for n in names], [b'<score/>', None, b'<score/>']); self.assertEqual(names[1]['tempos'], {'0': 92}); self.assertEqual((names[1]['shelf'], names[1]['entry'], names[1]['offset']), ('Own', '12', 0)); self.assertNotIn('path', names[0])

    def test_what_is_too_large_goes_on_in_a_second_file(self):
        about = lambda i: dict(id=i, title=i, composer='c', style='s', collection='k', kind='Solo', source='x', licence='l'); was = wholes.LARGEST; wholes.LARGEST = 1000
        try:
            with tempfile.TemporaryDirectory() as folder: made = wholes.pack([about('a'), about('b')], {}, {0: (os.urandom(700), {}), 1: (os.urandom(700), {})}, folder + '/T.wholes'); self.assertEqual(sorted(os.listdir(folder)), ['T-2.wholes', 'T.wholes'])
        finally: wholes.LARGEST = was
        self.assertEqual([m[1] for m in made], [1, 1])


if __name__ == '__main__': unittest.main()
