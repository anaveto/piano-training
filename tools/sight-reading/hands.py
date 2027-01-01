"""What a piece was written for, and whether two hands can play an exercise of it as it is printed.

hands.py FILE.scores... FILE.pieces...    every exercise and every whole piece of these files; what breaks the rule stands under BAD, with exit 1

Two staves and the word "Piano" make no piano piece: a band's parts, a choir's voices, a duet and a fiddle tune with its bass line come that way, too. So
make-extracts.py asks first what a piece is, and writes the answer into the file as `written`:
  piano      for the piano or another keyboard, by its composer and title. Its hands may cross and meet, as real piano music does.
  arranged   music of others, set for the piano.
  hymn       a hymnbook's page: four voices on two staves, as pianists play them.
Everything else stays out. In what is arranged and in hymns no hand reaches over the other and both never have the same key: that is where a second player's part, or a
singer's, was laid into the left or the right hand. Where that is so at a quarter of all places, the piece as a whole is none for one player (IN_ONE_PLACE). In a score that somebody sent in the left hand is also not above the right from the first note to the last, and does not lie low under a treble clef.
"""
import bisect, collections, math, os, re, sys
import xml.etree.ElementTree as ET
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__))]
import clefs

KINDS = 'piano', 'arranged', 'hymn'
STEP = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
# They wrote for the keyboard; what of theirs was written for others says so in its title (OTHERS).
KEYBOARD = set('''Beethoven|Mozart|J. S. Bach|Bach|C. P. E. Bach|Chopin|Bartók|Czerny|Handel|Haydn|Schubert|Tchaikovsky|Mendelssohn|Fanny Hensel|Liszt|Rameau|Schumann|Clara Schumann|Debussy|C. Debussy|Satie|Brahms|Duvernoy|Purcell|
Clementi|Grieg|Scarlatti|Ravel|Gurlitt|Scriabin|Beyer|Burgmüller|Petzold|Mussorgsky|Rachmaninoff|Albéniz|Lyadov|Hanon|Daquin|Köhler|MacDowell|Edward MacDowell|Alkan|Hummel|Granados|Saint-Saëns|Attwood|Hook|Dussek|Fauré|Field|
Couperin|Kuhlau|Diabelli|Berens|Telemann|Prokofiev|Shostakovich|Khachaturian|Poulenc|Messiaen|Federico Mompou|Joaquín Turina|Manuel de Falla|Sibelius|Moszkowski|Lili Boulanger|Alberto Ginastera|George Gershwin|Ernesto Nazareth|
Chiquinha Gonzaga|Nielsen|Janáček|Kabalevsky|Türk|Lemoine|Heller|Stephen Heller|Gade|Chaminade|Cécile Chaminade|Bruckner|Sofia Gubaidulina|Charles Ives|Krieger|Froberger|Sweelinck|Byrd|William Byrd|John Bull|Orlando Gibbons|
Frescobaldi|Antonio de Cabezón|Cimarosa|Lully|Glinka|Balakirev|Rubinstein|Anton Rubinstein|Dvořák|Strauss|Schoenberg|Webern|Berg|Szymanowski|Medtner|Reger|Smetana|Weber|Kozeluh|Paderewski|
Reinecke|Arensky|Christian Sinding|William Grant Still|Samuel Coleridge-Taylor|John Cage|György Ligeti|Tōru Takemitsu'''.replace('\n', '').split('|'))
# Pianists: what is written down from their playing is piano music, too.
PIANISTS = set('''Scott Joplin|Joplin|Joseph Lamb|James Scott|Percy Wenrich|Tom Turpin|George Botsford|May Aufderheide|Henry Lodge|Homer Denney|E. J. Stark|Euday Bowman|Euday L. Bowman|Charles L. Johnson|Tom Brier|Zez Confrey|Eubie Blake|
Jelly Roll Morton|James P. Johnson|Fats Waller|Art Tatum|Albert Ammons|Pine Top Smith|Meade Lux Lewis|Professor Longhair|Dr. John|Erroll Garner|Oscar Peterson|Bill Evans|Keith Jarrett|Chick Corea|Dave Brubeck|Thelonious Monk|
Red Garland|Wynton Kelly|Louis Moreau Gottschalk|Gottschalk|Ignacio Cervantes|Ernesto Lecuona|Zequinha de Abreu|William Bolcom|Nikolai Kapustin|Richard Tee|Vince Guaraldi|Philip Glass|Michael Nyman|Max Richter|Ludovico Einaudi|Einaudi|Yiruma|Yann Tiersen|Hania Rani|Nils Frahm|Dustin O’Halloran|Fabrizio Paterlini|Ryuichi Sakamoto|David Lanz|
George Winston|Kevin Kern|Jon Schmidt|Brian Crain|André Gagnon|Richard Clayderman|Alexis Ffrench|Peder B. Helland|Jamie Duffy|Tony Ann|Gibran Alcocer|Luo Ni|Jordan Rudess'''.replace('\n', '').split('|'))
OTHERS = re.compile(r"\barr\b|arr\.|arrang|transcri|adapt|cover|symphon|concerto|quartet|quintet|\btrio (?:in|no)|serenad|\bopera\b|overture|from the opera|lohengrin|walk[üu]re|tannh|nutcracker|sugar plum|swan lake|sleeping beauty|1812|romeo|"
                    r"blue danube|donau|radetzky|messiah|hallelujah|sarabande from|air on|ave maria|songs my mother|peer gynt|mountain king|anitra|morning mood|\baria\b|arie|zauberfl|figaro|flute|violin|cello|orchest|ode to joy|himno|ode à|"
                    r"requiem|lacrimosa|cantat|jesu,? joy|wachet|sleepers|chorale harmoni|pathetique theme|theme from|interview with|new world|largo from|hungarian dance|lied|wiegenlied|lullaby|st[äa]ndchen|jupiter|planets|psalm|salmo", re.I)
CHOIR = re.compile(r"\b(?:satb|ssaa?|ttbb|sab|barbershop|soprano\w*|sopran|alto|alti|contralto|tenor\w*|tenore|baritone|bari|choir|coro|chor|mass|missa)\b", re.I)
PLAYERS = re.compile(r"\b2 ?voices|\(2 voices\)|2voices|\bduets?\b(?! for pipes)|pianika|ac+ordi?on|german flute|arr\. for harp|\bflute (?:and|quartet|concerto)|for flute|audition violin|violin conc|guitare classique|for the harp by", re.I)
HANDS = re.compile(r"\b(?:right|left|upper|lower|rh|lh|r\.h|l\.h|hand|klavier|piano)\b", re.I)
THICK, CHORDS = 1.5, .28        # keys that a hand has down, on average; how many of its strokes have more than one
IN_ONE_PLACE = .25      # a band's piece that came as piano music on two staves has .75; arrangements for the piano that touch now and then have .01 to .1
OUTER = .3
SENT = 'musescore.com', 'zenodo.org'        # nobody has read these against an edition


def written(title, composer, names=(), credits=(), staves=(2,), played=()):
    """Of a piece one of KINDS, or why it is none. `names`: of the parts; `credits`: words on the first page; `staves` of each part;
    `played`: (hand, start, end) of its notes."""
    said = ' / '.join([title, *names, *credits]); own = ' / '.join(names)
    if PLAYERS.search(said): return 'two players or another instrument by name'
    if CHOIR.search(' / '.join([title, *credits[:3]])) or CHOIR.search(own): return 'a choir by name'
    if tuple(staves) == (1, 1) and not HANDS.search(said) and composer not in KEYBOARD | PIANISTS:
        down, more = zip(*strokes(played))
        return 'hymn' if min(more) >= CHORDS or min(down) >= THICK else 'a tune with a bass line, on two single staves'
    # A hymnbook that was read by machine: one part of this name, and nothing else on the page.
    if own == 'Grand Piano' and not credits: return 'hymn'
    if composer in PIANISTS or composer in KEYBOARD and not OTHERS.search(said): return 'piano'
    return 'arranged'


def notes(root):
    """(hand, start, end, key, struck) of each note but the small ones; of two parts the first is the right hand."""
    # Of three staves the exercise says which hand plays the middle one (extracts.py).
    hand = [int(h) for h in (root.get('hands') or '0 1').split()]
    out, parts = [], root.findall('part'); units = [int(d.text) for d in root.iter('divisions')] or [1]; whole = math.lcm(*units)
    for place, part in enumerate(parts):
        start, unit = 0, whole // units[0]
        for bar in part.findall('measure'):
            now = last = longest = 0
            for e in bar:
                if e.tag == 'attributes' and e.findtext('divisions'): unit = whole // int(e.findtext('divisions'))
                elif e.tag == 'note' and e.find('grace') is None and e.find('cue') is None:
                    length = int(e.findtext('duration') or 0) * unit; begin = last if e.find('chord') is not None else now; p = e.find('pitch')
                    if e.find('chord') is None: last, now = now, now + length
                    if p is not None and length and e.get('print-object') != 'no':
                        key = int(e.get('key') or 12 * (int(p.findtext('octave')) + 1) + STEP[p.findtext('step')] + round(float(p.findtext('alter') or 0)))
                        out.append((hand[min(len(hand), int(e.findtext('staff') or 1)) - 1] if len(parts) == 1 else min(place, 1), start + begin, start + begin + length, key, not any(t.get('type') == 'stop' for t in e.findall('tie'))))
                elif e.tag in ('backup', 'forward'): now += int(e.findtext('duration')) * unit * (-1 if e.tag == 'backup' else 1)
                longest = max(longest, now)
            start += longest
    return out


def strokes(played):
    """Of each hand the keys it has down on average where it strikes, and how many of its strokes have more than one."""
    out = []
    for hand in (0, 1):
        starts, ends = (sorted(n[at] for n in played if n[0] == hand) for at in (1, 2)); times = collections.Counter(starts)
        out.append((sum(bisect.bisect_right(starts, t) - bisect.bisect_right(ends, t) for t in times) / max(1, len(times)), sum(c > 1 for c in times.values()) / max(1, len(times))))
    return out


def meeting(root):
    """At the places where a hand strikes while both are down, what sounds on counted: how many places, at how many both meet on one key, the left hand reaches over the right, lies above it as a whole."""
    all_ = notes(root); both = same = over = above = 0
    for t in sorted({n[1] for n in all_ if n[4]}):
        right, left = ([n for n in all_ if n[0] == hand and n[1] <= t < n[2]] for hand in (0, 1))
        if not right or not left: continue
        high, low = max(n[3] for n in left), min(n[3] for n in right)
        both += 1; over += high > low; above += min(n[3] for n in left) > max(n[3] for n in right)
        same += high == low       # one key for both under a hand that reaches over is a place where the hands cross
    return both, same, over, above


def apart(root, kind, source=''):
    """Why an exercise is not for two hands of one player as it is printed; nothing where it is."""
    if kind not in KINDS: return f'not for the piano: {kind}'
    both, same, over, above = meeting(root); sent = any(s in source for s in SENT)
    if kind == 'piano' and sent and above == both > 0: return 'the left hand above the right from the first note to the last'
    if kind != 'piano' and (over or same): return 'the hands cross' if over else 'both hands on one key'
    return 'a low left hand under a treble clef' if sent and low(root) else None


def low(root):
    """Whether the left hand has a run of four notes or more under a treble clef that need a ledger line each more than under the bass clef."""
    staff = clefs.Staff(root.find('part'), 2); now, run = clefs.BASS, []
    def is_low(): return now[0] == 'G' and len(run) >= 4 and sum(clefs.ledger(k, now) - clefs.ledger(k, clefs.BASS) for k in run) >= len(run)
    for index in range(len(staff.bars)):
        for _, kind, what in sorted([(t, 0, c) for t, c in staff.clefs[index]] + [(t, 1, k) for t, k in staff.notes[index]], key=lambda e: e[:2]):
            if kind: run.append(what)
            elif what != now:
                if is_low(): return True
                now, run = what, []
    return is_low()


def for_two(places):
    """Whether a piece that is no work for the keyboard has its hands in one place too often; `places`: what `meeting` says of each of its extracts."""
    return sum(same + over for _, same, over, _ in places) >= IN_ONE_PLACE * max(1, sum(p[0] for p in places))


def misplaced(root):
    """Why the voices of a whole piece stand on the wrong staves, or None. One staff alone has both hands; or one hand has the lowest and the highest key at once,
    at OUTER of the places where both sound: so the bass of a score with a staff for each voice went to the right hand. In piano works that is .27 at most (1,582 pieces)."""
    all_ = notes(root); both = outer = 0
    if len({n[0] for n in all_}) < 2: return 'both hands on one staff'
    begin = collections.defaultdict(list); down = [], []
    for n in all_: begin[n[1]].append(n)
    for t in sorted(begin):
        for hand in down: hand[:] = [n for n in hand if n[2] > t]
        for n in begin[t]: down[n[0]].append(n)
        if not all(down) or not any(n[4] for n in begin[t]): continue
        right, left = ([n[3] for n in hand] for hand in down)
        both += 1; outer += min(right) < min(left) and max(right) > max(left) or min(left) < min(right) and max(left) > max(right)
    if outer >= OUTER * max(20, both): return 'one hand has the lowest and the highest voice'


def clef(root):
    """Whether a clef is none for the piano, hidden, one of two at one time, or holds already."""
    if all(len(p.findall('.//clef')) == max([int(e.text) for e in p.iter('staves')] or [1]) for p in root.findall('part')) and not any(clefs.read(c) not in (clefs.TREBLE, clefs.BASS) for c in root.iter('clef')): return None
    return 'a clef too many, hidden or not for the piano' if any(clefs.tidy(p, staff + 1) for p in root.findall('part') for staff in range(max([int(e.text) for e in p.iter('staves')] or [1]))) else None


def pieces(path):
    """The same for whole pieces: Repertoire, Studies, Chorales. The user's own scores stay as they are."""
    import json, lzma, struct
    data = open(path, 'rb').read(); works = json.loads(data[8:8 + struct.unpack('<I', data[4:8])[0]]); bad = []
    for x in works:
        root = ET.fromstring(lzma.decompress(data[x['offset']:x['offset'] + x['length']])); why = misplaced(root) or clef(root)
        # Verovio counts time in 32 bits: beyond them signs stand anywhere, and the dashes of a "cresc." never end.
        if not why and max(int(d.text) for d in root.iter('divisions')) >= 2 ** 27: why = 'a time unit too small to count in'
        if why: bad.append((x['id'], 1, 'end', why))
    return path, len(works), bad


def look(path):
    """What of a file breaks the rule: [(piece, bar, bars, why)], and how many exercises it has."""
    import json, lzma, struct
    if path.endswith('.pieces'): return pieces(path)
    data = open(path, 'rb').read(); count, end, length = struct.unpack('<III', data[4:16]); works = json.loads(lzma.decompress(data[end:end + length])); rows, bad = collections.defaultdict(list), []
    for i in range(count):
        work, bar, _, line, bars = struct.unpack('<HHHHB', data[16 + 28 * i:25 + 28 * i]); rows[work].append((bar, bars, line))
    for work, own in rows.items():
        x = works[work]; lines = lzma.decompress(data[x['offset']:x['offset'] + x['length']]).decode().split('\n')
        for bar, bars, line in own:
            root = ET.fromstring(lines[line]); why = apart(root, x['written'], x['source']) if 'written' in x else 'nobody has said what it was written for (`written`)'
            why = why or (None if path.endswith('Own.scores') else clef(root))
            if why: bad.append((x['id'], bar, bars, why))
    return path, count, bad


if __name__ == '__main__':
    from multiprocessing import Pool
    failed = 0
    with Pool(4) as pool:
        for path, count, bad in pool.imap(look, sorted(sys.argv[1:]), chunksize=1):
            why = collections.Counter(b[3] for b in bad); failed += len(bad)
            print('BAD ' if bad else 'ok  ', f"{path.split('/')[-1]}: {count} {'pieces' if path.endswith('.pieces') else 'exercises'}" + ''.join(f'; {n} {w}' for w, n in why.most_common()) + ''.join(f'\n       {i}:{a}-{n} {w}' for i, a, n, w in bad[:5]))
    sys.exit(failed > 0)
