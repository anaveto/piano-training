#!/usr/bin/env python3
"""Pages for the check of the photo reading: groups of every number from 2 to 40, in both hands, with and without a bracket, with rests in them and
with notes of two lengths, in Verovio's fonts.   draw-groups.py FOLDER [NUMBER,NUMBER...]
FOLDER/PAGE.musicxml is what is printed, PAGE.svg the page (a picture of it: rsvg-convert -h 2600 -b white PAGE.svg -o PAGE.png)."""
import pathlib, random, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "verovio"))
from library import library
verovio = library()

folder = pathlib.Path(sys.argv[1]); folder.mkdir(parents=True, exist_ok=True)
numbers = [int(n) for n in sys.argv[2].split(",")] if len(sys.argv) > 2 else range(2, 41)
rnd, QUARTER, NAMES = random.Random(7), 5040 * 8, {4: "quarter", 8: "eighth", 16: "16th", 32: "32nd", 64: "64th"}
FLAGS = {4: 0, 8: 1, 16: 2, 32: 3, 64: 4}


def time_of(n):
    """Whose time they take: the next smaller power of two; two, four and eight three quarters as many."""
    return 1 << n.bit_length() - 1 if n & n - 1 else 3 * n // 4 if n > 2 else 3


class Hand:
    def __init__(self, staff): self.staff, self.at = staff, rnd.randint(-2, 2)

    def note(self, kind, ticks, rest=False, group=None, beams=(), marks="", dot=False):
        if rest: what = "<rest/>"
        else:
            self.at = max(-3, min(6, self.at + rnd.choice([-1, 1, 1, -1, 2, -2] if group else [-3, -2, 2, 3])))
            step = self.at + (32 if self.staff == 1 else 20)
            what = f"<pitch><step>{'CDEFGAB'[step % 7]}</step><octave>{step // 7}</octave></pitch>"
        return (f"<note>{what}<duration>{ticks}</duration><voice>{4 * self.staff - 3}</voice><type>{NAMES[kind]}</type>" + "<dot/>" * dot
                + (f"<time-modification><actual-notes>{group[0]}</actual-notes><normal-notes>{group[1]}</normal-notes></time-modification>" if group else "") + f"<staff>{self.staff}</staff>"
                + "".join(f'<beam number="{i + 1}">{beam}</beam>' for i, beam in enumerate(beams)) + (f"<notations>{marks}</notations>" if marks else "") + "</note>")

    def group(self, n, look, ticks):
        kind = round(4 * time_of(n) * QUARTER / ticks); own = [(kind, False)] * n
        if look == "rest": own[0 if rnd.random() < 0.5 else n // 2] = (kind, True)
        if look == "mixed": k = rnd.choice([0, n - 2, n // 2]); own[k:k + 2] = [(kind // 2, False)]
        beams, run = [()] * len(own), []
        for i, (type_, rest) in enumerate(own + [(4, True)]):
            if not rest: run.append(i); continue
            for k, at in enumerate(run if len(run) > 1 else []):
                before, own_, after = (FLAGS[own[run[p]][0]] if 0 <= p < len(run) else 0 for p in (k - 1, k, k + 1))
                beams[at] = ["continue" if min(before, after) >= level else "begin" if after >= level else "end" if before >= level else "forward hook" if k + 1 < len(run) else "backward hook" for level in range(1, own_ + 1)]
            run = []
        out, used, passed = "", 0, 0.0
        for i, ((type_, rest), beam) in enumerate(zip(own, beams)):
            passed += ticks / n * kind / type_
            mark = f'<tuplet type="start" number="1" bracket="{"yes" if look in ("bracket", "rest") else "no"}"/>' if i == 0 else '<tuplet type="stop" number="1"/>' if i == len(own) - 1 else ""
            out += self.note(type_, round(passed) - used, rest, (n, time_of(n)), beam, mark)
            used = round(passed)
        return out


def page(name, cases, font):
    """So many bars, each with one group; whether they are one page."""
    hands, bars, last = {1: Hand(1), 2: Hand(2)}, "", None
    for number, (n, look, staff) in enumerate(cases):
        three = n & n - 1 == 0; time, beat = ((6, 8), 3 * QUARTER // 2) if three else ((4, 4), QUARTER); whole = time[0] * 4 * QUARTER // time[1]
        head = (f"<divisions>{QUARTER}</divisions><key><fifths>0</fifths></key>" if number == 0 else "") + (f"<time><beats>{time[0]}</beats><beat-type>{time[1]}</beat-type></time>" if time != last else "")
        if number == 0: head += '<staves>2</staves><clef number="1"><sign>G</sign><line>2</line></clef><clef number="2"><sign>F</sign><line>4</line></clef>'
        last, fits = time, [ticks for ticks in (beat, 2 * beat, 4 * beat) if ticks <= whole and 4 * time_of(n) * QUARTER / ticks in (8, 16, 32)]
        ticks, parts = fits[-1] if n > 12 or number // 2 % 2 else fits[0], {}
        for hand in hands.values():
            plain = "".join(hand.note(4, beat, dot=three) for _ in range((whole - (ticks if hand.staff == staff else 0)) // beat))
            group = hand.group(n, look, ticks) if hand.staff == staff else ""
            parts[hand.staff] = group + plain if rnd.random() < 0.5 else plain + group
        bars += f'<measure number="{number + 1}">{f"<attributes>{head}</attributes>" if head else ""}{parts[1]}<backup><duration>{whole}</duration></backup>{parts[2]}</measure>'
    text = f'<?xml version="1.0"?><score-partwise version="4.0"><part-list><score-part id="P1"><part-name/></score-part></part-list><part id="P1">{bars}</part></score-partwise>'
    kit = verovio.toolkit()
    kit.setOptions({"pageWidth": 2100, "pageHeight": 2970, "scale": 42, "breaks": "auto", "footer": "none", "header": "none", "font": font})
    kit.loadData(text)
    (folder / f"{name}.musicxml").write_text(text); (folder / f"{name}.svg").write_text(kit.renderToSVG(1))
    return kit.getPageCount() == 1


cases, count = [(n, look, staff) for n in numbers for look in ("plain", "bracket", "rest", "mixed") for staff in (1, 2) if n > 2 or look in ("plain", "bracket")], 0
while cases:
    size, state, name = min(24, len(cases)), rnd.getstate(), f"d{count:02}"
    while not page(name, cases[:size], ("Leipzig", "Gootville", "Bravura")[count % 3]): size -= 1; rnd.setstate(state)
    print(name, size, "bars:", cases[0][0], "to", cases[size - 1][0]); cases, count = cases[size:], count + 1
