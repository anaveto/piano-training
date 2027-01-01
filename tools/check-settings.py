"""Every row of settings stands in the tree of PianoTraining/Tree.swift, so that the menu and its search have it, and none that was there is gone.
   check-settings.py [commit]: with a commit, the names of its rows are looked for in the tree of now."""
import glob, os, re, subprocess, sys

ROW = re.compile(r'(?<![\w.])(?:Toggle|Picker|Menued|Choice|Labeled|Number|BareNumber|Levels|OwnLevel|Factor|Seconds|Limit|ChordCount|Tint|Typed|Chosen|KeyPicker)\((?:Words\()?("(?:[^"\\]|\\\((?:[^()]|\([^()]*\))*\)|\\.)*"|\.\w+)')
# What belongs to one piece, book, scan or search, and the choice of a value within a row.
OTHER = {'SheetEditor.swift', 'BooksView.swift', 'IdentifyView.swift', 'LearningView.swift', 'ScorePages.swift', 'ChordsView.swift', 'PiecesView.swift', 'Rows.swift', 'StatisticsView.swift', 'BarChoice.swift', 'FewBarsView.swift',
         'SheetPick.swift', 'SheetRepair.swift', 'SignButtons.swift', 'SkillsView.swift', 'PieceScores.swift', 'EditorWays.swift', 'SheetSigns.swift', 'RepertoireScore.swift'}
WITHIN = {('RepertoirePiece', None), ('PrintSheet', None), ('RhythmMaterial', '"Each beat"'), ('NotePicker', None), ('SoundSettings', '"Settings of"'),
          # What a page shows, and no setting.
          ('CategoryPage', '"Training"'), ('StatisticsPage', '"Time"'), ('MostListedView', None),
          # Of one piece and its recordings: whose way of playing stands on the page, and which part of a recording is kept.
          ('PerformancesView', '"Kind of music"'), ('RecordingView', '"Which part"'),
          # “Free tempo” of the menu, as two words side by side.
          ('SightSetupView', '"Beat"')}


def rows(name, text):
    """(struct, whether it is a part of the tree, name of the row, line)"""
    found, now, part = [], '', False
    for number, line in enumerate(text.split('\n'), 1):
        head = re.match(r'(?:@MainActor )?(?:private )?(?:struct|extension|enum|final class|class) (\w+)(?:<[^{]*>)?(?:: ([^{]*))?', line)
        if head:
            now, part = head[1], bool(re.search(r'\b(Rowed|Row|Part)\b', head[2] or '')) or (now == head[1] and part)
        # A page that says itself what a search finds on it.
        if re.match(r'    (private )?static (func|var) nodes\b', line): part = True
        if line.strip().startswith('//'): continue
        for row in ROW.finditer(line):
            # What a start page shows besides stands elsewhere in the tree.
            found.append((now, part and 'OnStart {' not in line[:row.start()], row[1], number))
    return found


def read(commit=None):
    if not commit: return {os.path.basename(f): open(f).read() for f in glob.glob('PianoTraining/*.swift')}
    names = subprocess.run(['git', 'ls-tree', '--name-only', commit, 'PianoTraining/'], capture_output=True, text=True, check=True).stdout.split()
    return {os.path.basename(f): subprocess.run(['git', 'show', f'{commit}:{f}'], capture_output=True, text=True, check=True).stdout for f in names if f.endswith('.swift')}


os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
now, bad = read(), 0
tree, names = set(), set()
for file, text in sorted(now.items()):
    if file in OTHER: continue
    # A page is a part from its `nodes` on, wherever they stand in it.
    listed = {m for m in re.findall(r'\nstruct (\w+)[^\n]*\{(?:(?!\n\}).)*?\n    (?:private )?static (?:func|var) nodes\b', text, re.S)}
    for struct, part, name, line in rows(file, text):
        if part or struct in listed: tree.add(name); continue
        if (struct, None) in WITHIN or (struct, name) in WITHIN: continue
        names.add((file, line, struct, name))
# A shared row by its short name may stand twice; one of the two has to be in the tree.
for file, line, struct, name in sorted(names):
    if name not in tree:
        bad += 1; print(f'BAD  {file}:{line} {struct}: {name} stands on a page outside the tree')
whole = '\n'.join(now.values())
if len(sys.argv) > 1:
    old = {(f, n) for f, text in read(sys.argv[1]).items() if f not in OTHER for s, _, n, _ in rows(f, text) if (s, None) not in WITHIN and (s, n) not in WITHIN}
    own = {n for _, n in old}
    gone = {n for n in own if n not in tree and not re.search(r'Words\(' + re.escape(n), whole)}
    print(f'     {len(own)} names of rows in {sys.argv[1]}, {len(own - gone)} of them in the tree of now')
    for n in sorted(gone): bad += 1; print(f'BAD  {n} is not in the tree')
print(f'BAD  {bad}' if bad else f'ok   every row of settings stands in the tree, {len(tree)} names')
sys.exit(bool(bad))
