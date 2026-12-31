#!/usr/bin/env python3
"""Titles without what does not belong there: the composer, who stands beside them, the uploader's words, TeX's accents, capitals.

    python3 titles.py NAME.scores...      writes the names in the files again; prints what changed, with -n without writing
"""
import json, lzma, re, struct, sys, unicodedata

TEX = [(r"\\ss", "ß"), (r"\\aa", "å"), (r"\\AA", "Å"), (r"\\ae", "æ"), (r"(?<=n)\\c(?=o)", "ç"), (r"\\c", "ç"), (r"(?<=sk)\\o", "ø"), (r"\\\"?o", "ö"), (r"\\'a", "á"), (r"\\'E", "É"), (r"\\'?e", "é"), (r"\\\"?a", "ä"), (r"\\\"?u", "ü")]
# UTF-8 read as Latin letters, with a part of the bytes lost.
LOST = re.compile(r"[ÐÑ][^A-Za-z]*[ÐÑ]|Ñîí|[æèéå][³´äåæçè][^ ]*|[ÙØ][^A-Za-z]*[ÙØ]|[ìëí][^a-z]*[ìëí]")
# The same where the letter can be told: a flat behind its note, é, and what stood in wide brackets.
TOLD = [(r"\b([A-G])â(?![a-z])", r"\1♭"), (r"(?<=[a-z])Ã(?=[a-z])", "é"), (r"\s*ï¼.*", ""), ("dzÄvÄbas", "dzīvības"), ("Åmierci", "śmierci"), ("Å¼ywota", "żywota"), (r"^Mozart sym4o .*", "Symphony No. 40")]
# The first names of composers who stand here with one name.
FIRST = {"bach": "johann sebastian", "beethoven": "ludwig van", "mozart": "wolfgang amadeus wa", "chopin": "frederic francois", "debussy": "claude achille", "schumann": "robert", "scarlatti": "domenico", "grieg": "edvard",
         "joplin": "scott", "bartok": "bela", "field": "john", "tchaikovsky": "pyotr peter ilyich ilich", "satie": "erik", "handel": "george georg frideric friedrich", "liszt": "franz", "pachelbel": "johann",
         "rachmaninoff": "sergei sergey", "czerny": "carl", "schubert": "franz peter", "haydn": "franz joseph", "mendelssohn": "felix bartholdy", "vivaldi": "antonio", "foster": "stephen collins", "brahms": "johannes",
         "wagner": "richard", "purcell": "henry", "ravel": "maurice", "clementi": "muzio", "strauss": "johann richard", "telemann": "georg philipp", "verdi": "giuseppe", "duvernoy": "jean baptiste jb", "burgmuller": "friedrich",
         "rameau": "jean philippe", "couperin": "francois", "scriabin": "alexander", "elgar": "edward", "holst": "gustav", "gounod": "charles", "dvorak": "antonin", "saintsaens": "camille", "bizet": "georges", "albeniz": "isaac",
         "faure": "gabriel", "mussorgsky": "modest", "offenbach": "jacques", "borodin": "alexander", "gluck": "christoph willibald", "diabelli": "anton", "kuhlau": "friedrich", "sousa": "john philip", "puccini": "giacomo"}
# What arrangers write about their sheets.
WORDS = r"(piano|pianos|solo|keyboard|cover|version|versions|arr|arr\.|arrangement|arranged|arrangements|transcription|transcribed|transcript|sheet|sheets|music|score|easy|easier|simple|simplified|intermediate|advanced|" \
        r"beginner|beginners|hard|difficult|medium|level|accurate|full|complete|short|shortened|original|official|free|draft|wip|tutorial|lesson|leadsheet|duet|for|the|a|an|and|in|of|to|my|very|with|lyrics|chords|" \
        r"epic|beautiful|crazy|jazz|own|new|updated|revised|final|motm|special|grand|hands|two|hand|pdf|download|midi|musescore|\d+|[&+/,.!-])"
ABOUT = re.compile(r"\b(piano|solo|cover|version|arr|arrangement|arranged|transcription|transcribed|sheet|easy|simplified|intermediate|beginners?|advanced|accurate|draft|wip|tutorial|motm|leadsheet|midi|musescore)\b", re.I)
SMALL = {"a", "an", "and", "the", "of", "to", "in", "on", "at", "by", "for", "from", "with", "or", "de", "du", "des", "la", "le", "les", "el", "do", "da", "di", "del", "della", "et", "und", "der", "die", "das", "von", "y", "e"}


def plain(text):
    return re.sub(r"[^a-z0-9а-я]", "", unicodedata.normalize("NFKD", text).lower())


def is_about(part):
    """Nothing but words about the sheet."""
    words = re.findall(r"[^\s()\[\]\"“”]+", part)
    return bool(ABOUT.search(part)) and all(re.fullmatch(WORDS, w.strip(":;!,.") or "-", re.I) for w in words)


def is_name(part, composer, sure=False):
    """The composer in one of the usual ways: the family name, alone, or with first names, letters or years. `sure`: no other first names, no brackets."""
    if sure and re.search(r"[()\[\]]", part): return False
    own, whole = plain(re.sub(r"\(.*?\)|\d+", "", part)), plain(composer)
    every = [plain(w) for w in re.findall(r"[^\s.,]+", composer) if plain(w)]
    names = [w for w in every if len(w) > 1]
    if not own or not names: return False
    if own == whole or own == names[-1] and (not sure or len(names) == 1): return True
    words = [plain(w) for w in re.findall(r"[^\s.,]+", re.sub(r"\(.*?\)|\d+", " ", part)) if plain(w)]
    first = FIRST.get(names[-1], "").split(); initials = {n[0] for n in every + first}
    if names[-1] not in words or len(words) > 5 or len(words) < 2: return False
    # Other first names of the same family name, as "Chas. H." and "Charles H.": the first letters agree.
    return all(w in names or w in first or w in ("and", "van", "von", "de") or len(w) == 1 and w in initials or not sure and not first and w[0] in initials for w in words)


def cased(title):
    out = []
    for i, word in enumerate(title.split(" ")):
        if re.fullmatch(r"[IVXLC]+[.:]?", word) and word not in ("I", "MIX"): out.append(word)
        elif i and word.lower() in SMALL: out.append(word.lower())
        else: out.append("/".join("-".join(p[:1].upper() + p[1:].lower() if not p[:1] in "('\"“" else p[:2].upper() + p[2:].lower() for p in part.split("-")) for part in word.split("/")))
    return " ".join(out)


def clean(title, composer=""):
    for _ in range(3):
        new = once(title, composer)
        if new == title: break
        title = new
    return title


def once(title, composer):
    before = title.strip()
    for old, new in TOLD: title = re.sub(old, new, title)
    title = re.sub("[\U0001F000-\U0001FAFF\u2600-\u265F\u2670-\u27BF\uFE0F]", "", re.sub("\\s*\uff5c\\s*", " / ", re.sub(r"【([^【】]*)】", r" (\1)", title)))
    if LOST.search(title):
        left = [part.strip(" .,-/") for part in re.findall(r"[A-Za-z][\w .,'-]{3,}", re.sub(r"[^\x00-\x7f]+", "|", title))]
        best = max(left, key=len) if left else ""
        return best if plain(best) and plain(best) != plain(composer) else "Without a title"
    for old, new in TEX: title = re.sub(old, new, title)
    if "_" in title and " " not in title: title = title.replace("_", " ")
    title = re.sub(r"\s+", " ", re.sub(r"\s~+\s", " – ", title)).strip()
    title = re.sub(r"^Traditional music - ", "", title)
    title = re.sub(r"[.!]?\s*More accurate reproduction than IMSLP!?|\bBezeichnung standardisiert: ", "", title)
    title = re.sub(r"\([^()]*\)", lambda own: own[0].replace("|", "/"), title)
    # In brackets: the composer, or words about the sheet.
    for part in re.findall(r"\([^()]*\)|\[[^\[\]]*\]", title):
        if is_about(part) or composer not in ("Traditional", "Various", "") and is_name(part[1:-1], composer): title = title.replace(part, " ")
    title = re.sub(r"\s+", " ", title).strip()
    # Between dashes and bars: the same.
    parts = re.split(r"(\s*[|–—]\s*|\s+-+\s+|:\s+(?=\D))", title)
    kept, marks = [], []
    for i in range(0, len(parts), 2):
        part = parts[i].strip()
        # A name and the whole title once more: that and what follows goes.
        if kept and len(plain(kept[0])) > 4 and plain(part).find(plain(kept[0])) > 2: break
        gone = not part or is_about(part) or composer not in ("Traditional", "Various", "") and is_name(part, composer)
        if not gone: kept.append(part); marks.append(parts[i - 1] if i and len(kept) > 1 else "")
    title = "".join(m + k for m, k in zip(marks, kept))
    title = re.sub(r"\s*\|\s*", " – ", title)
    if composer not in ("Traditional", "Various", ""):
        found = re.search(r"\s+by\s+([^:()]+)(\([^()]*\))?$", title, re.I)
        if found and is_name(found[1], composer): title = title[:found.start()]
        found = re.match(r"(.+?)(?:'s|’s)\s+(?=\S)", title)
        if found and is_name(found[1], composer): title = title[found.end():]
        # The name in front without a sign between.
        found = re.match(r"((?:[^\s]+ ){1,3}?)(?=[A-Z0-9“\"(])", title)
        while found and len(plain(title[found.end():])) > 3:
            if is_name(found[1], composer, True): title = title[found.end():]; break
            longer = re.match(r"((?:[^\s]+ ){%d})(?=[A-Z0-9“\"(])" % (found[1].count(" ") + 1), title)
            if not longer or longer[1].count(" ") > 4: break
            found = longer
    # At the end without brackets.
    title = re.sub(r"(?<!\bpour)(?<!\bfor)(?<!\bper)(?<!\bfür)(?<!\bà)[\s,–-]+(?:for |on )?(?:(?:very |solo |easy |jazz |beginner |intermediate |advanced |simple |epic )*piano(?: solo| cover| arr\.?| arrangement| version| sheet music| transcription)?|(?:simplified|piano|easy|full|short) version|easy solo|sheet music|draft|cover|arr\.?)$", "", title, flags=re.I) or title
    if composer not in ("Traditional", "Various", "") and len(plain(composer)) > 4:
        words = title.split(" ")
        for size in range(min(5, len(words) - 1), 0, -1):
            rest = " ".join(words[:-size]).rstrip(" ,-–")
            if is_name(" ".join(words[-size:]).strip("-–"), composer, True) and len(plain(rest)) > 2 and rest.split(" ")[-1].lower() not in SMALL: title = rest; break
    # Cut off within brackets.
    if title.count("(") > title.count(")") and title.rindex("(") > 2: title = title[:title.rindex("(")]
    # Letters that are left of a name.
    title = re.sub(r"\s+[-–]\s+(?:(?:[A-Z]|Dr|Mrs?|Rev)\.\s*)+$", "", title)
    title = re.sub(r"[\s,;:–-]+$", "", title).strip()
    letters = [c for c in title if c.isalpha()]
    if len(letters) > 6 and all(c.isupper() for c in letters): title = cased(title)
    title = title[:1].upper() + title[1:]
    return title if len(plain(title)) > 1 else before


def by(composer):
    """The composer; an address or signs alone are none."""
    if LOST.search(composer): return "Traditional"
    return "Various" if re.search(r"https?:|www\.|\.(com|org|net)\b|@", composer, re.I) or not re.search(r"[^\W\d_]", composer) else composer


def main(paths):
    dry = "-n" in paths; count = 0
    for path in (p for p in paths if p != "-n"):
        data = open(path, "rb").read(); n, end, size = struct.unpack("<III", data[4:16])
        rows = json.loads(lzma.decompress(data[end:end + size]))
        for row in rows:
            row["composer"] = by(row["composer"])
            new = clean(row["title"], row["composer"])
            if new != row["title"]: count += 1; print(row["composer"], "|", row["title"], "->", new); row["title"] = new
        if not dry:
            names = lzma.compress(json.dumps(rows, ensure_ascii=False).encode(), preset=6)
            open(path, "wb").write(data[:4] + struct.pack("<III", n, end, len(names)) + data[16:end] + names)
    print(count, "titles changed")


if __name__ == "__main__": main(sys.argv[1:])
