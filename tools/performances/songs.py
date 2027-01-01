#!/usr/bin/env python3
"""Which song a video plays: what Deezer finds under the video's title, ten answers each, 8 requests a second at the most. make.py takes the one that the title names.
   songs.py titles.json OUT.jsonl"""
import collections, concurrent.futures, json, re, sys, threading, time, unicodedata, urllib.parse, urllib.request
NOISE = r"\b(?:\d+ ?(?:yrs?|years?)(?: old)?|piano|cover(?:ed)?|tutorial|synthesia|sheets?|music sheets?|sheet ?music|score|midi|solo|version|ver|arr(?:angement|anged)?|performance|instrumental|karaoke|official|video|audio|live|hd|4k|easy|hard|advanced|beginner|intermediate|free|download|pdf|how to play|by ear|full|slow|fast|insane|epic|emotional|beautiful|relaxing|mv|ost|op|ed|bgm|작곡|편곡|연주|피아노|커버|악보|楽譜|ピアノ|弾いてみた|鋼琴|钢琴)\b"
def asked(title):
    title = re.sub(r"#\S+|[\U0001F000-\U0001FAFF\u2600-\u27BF]", " ", title); title = re.sub(NOISE, " ", title, flags=re.I)
    return re.sub(r"\s+", " ", re.sub(r"[^\w' ]+", " ", title)).strip()[:80]
# Songs and singers under the name they have in Latin letters; nothing: no song.
LATIN = {"アイドル": "Idol", "마법의 성 Magic Castle": "Magic Castle", "群青": "Gunjo", "시작": "Start Over", "그대라는 시": "All About You", "버퍼링 Glitch Mode": "Glitch Mode", "너에게 난 나에게 넌": "Me to You, You to Me", "서른 즈음에": "Around Thirty", "紅蓮華": "Gurenge", "いとしのエリー": "Itoshi no Ellie",
         "그대 내맘에 들어오면은": "When You Come into My Heart", "靴の花火": "Kutsu no Hanabi", "잠 못 드는 밤 비는 내리고": "Sleepless Rainy Night", "絆ノ奇跡": "Kizuna no Kiseki", "悪魔の子": "Akuma no Ko", "涙そうそう": "Nada Sousou", "打上花火": "Uchiage Hanabi", "사랑은 늘 도망가": "Love Always Runs Away", "인생의 회전목마": "Merry-Go-Round of Life",
         "前前前世": "Zenzenzense", "홍연": "Red Ties", "향기로운 추억": "Fragrant Memories", "すずめ feat.十明": "Suzume", "見上げてごらん夜の星を": "Miagete Goran Yoru no Hoshi wo", "どんなときも": "Donna Toki mo", "カエルの歌": "Kaeru no Uta", "水平線": "Suiheisen", "탄지로의 노래": "Kamado Tanjiro no Uta", "天官赐福": "Hong Jue", "花に亡霊": "Hana ni Bourei", "すずめ": "Suzume", "千本桜": "Senbonzakura", "月光花": "Gekkouka", "銀河鉄道999": "Galaxy Express 999", "卒業写真": "Sotsugyo Shashin", "러브레터": "Love Letter", "가을이 오면": "When Autumn Comes", "아로하": "Aloha", "마음을 드려요": "I Give You My Heart",
         "바람이 지나가는 길": "Path of the Wind", "변하지 않는 것": "Kawaranai Mono", "아무것도 아니야": "Nandemonaiya", "비와 당신": "Rain and You", "취기를 빌려": "Slightly Tipsy", "화이트 크리스마스": "White Christmas", "向日葵": "Sunflower Slow Drag", "삶으로": "By Life", "하나님의 은혜": "The Grace of God", "비": None,
         "浜辺の歌": "Hamabe no Uta", "赤とんぼ": "Akatombo", "너를 태우고": "Carrying You", "お気に召すまま": "Okinimesu mama", "チューリップ": None, "언제나 몇번이라도": "Always with Me", "바다가 보이는 마을": "A Town with an Ocean View", "春よ来い": "Haru yo Koi", "브레이브걸스": "Brave Girls", "サザンオールスターズ": "Southern All Stars", "ヨルシカ": "Yorushika", "이문세": "Lee Moon-sae", "안예은": "Ahn Ye-eun", "조정석": "Cho Jung-seok"}
def latin(name):
    """a name in Latin letters: from the list, or what stands in Latin letters behind the other signs; nothing: no song"""
    name = unicodedata.normalize("NFKC", name).strip()
    if name in LATIN: return LATIN[name]
    behind = re.fullmatch(r"[^A-Za-z]*[\u2e80-\uffef][^A-Za-z]*?\W*([A-Za-z][A-Za-z ,'’-]{3,}?)\W*", name)
    return behind[1] if behind else name
def words(text): return re.findall(r"\w+", "".join(c for c in unicodedata.normalize("NFKD", unicodedata.normalize("NFKC", text).lower().replace("&", " and ").replace("'", "").replace("’", "")) if not unicodedata.combining(c)))
def holds(all_, some): return bool(some) and any(all_[i:i + len(some)] == some for i in range(len(all_) - len(some) + 1))
FROM = re.compile(r"[\(\[](?:theme )?(?:from|de|aus) (.+?)[\)\]]", re.I)
# Names that many pieces have: they say which one only together with the maker or the film.
# A series that Deezer has as a song.
SERIES = {tuple(words("天官赐福")): "heaven", tuple(words("도깨비")): "goblin"}   # and the word that its name in Latin letters begins with
MANY = {tuple(x.split()) for x in "theme|main theme|main title|theme song|title theme|end title|end credits|opening|ending|intro|outro|interlude|prelude|etude|waltz|nocturne|ballade|ballad|lullaby|love song|love theme|sing along|christmas|christmas music|piano|piano solo|solo|song|new and improved|valentines day|instrumental|music|untitled|improvisation|soundtrack|anime|epic|sad|dark|again and again".split("|")}
# A player's own piece, or music made for the background: a known song of this name is another one.
OWN = re.compile(r"\boriginal\b(?! (?:song|lyrics?|key|sound|motion|tv|anime|game|soundtrack))|copyright|royalty|free music|music for|relaxing|cinematic|atmospheric|ambient|meditation|uplifting|background|official audio|\b(?:romantic|sad|beautiful|playful|peaceful|calm|dark|emotional|happy) (?:\w+ )?(?:piano|music)\b", re.I)
SPLIT = re.compile(r"[|ㅣ/\[\](){}:\"“”‘「」『』【】]+| [-–—~] ")
ALBUM = re.compile(r"soundtrack|\bscore\b|motion picture|\bost\b|original game|piano collection", re.I)
MORE = r"\b(?:transcription|jazz|ballad|medium|level|bossa ?nova|swing|ragtime|kpop|k pop|pop|ccm|acoustic|original|key|tempo|mr|new ?age|sad|calm|music|theme|lyrics|cover by.*|by .*|feat.*|from .*)\b"
def base_of(name): return re.sub(r"\s*[\(\[].*$|\s+/\s.*$|\s+[-–] (?:from|theme|main|live|remaster|single|radio|piano|instrumental).*$", "", name, flags=re.I).strip(" \"“”")
def song(title, found, channel="", film=True, covers=True):
    """(song, artist or nothing, how much it is heard, whether the title names the artist, the film or the game) that a video's title names among Deezer's answers, or nothing. Sure where the artist, the film or the game stands in the title, too; else only for a much heard song of a name long enough. `film`: whether the name of the film or the game may stand for its music; `covers`: whether the channel plays other people's songs."""
    said, best, rest, channel = words(title), None, words(asked(title)), words(channel); sources = [words(m[1]) for x in found + [[title]] for m in [FROM.search(x[0])] if m and words(base_of(x[0])) != words(m[1])]   # the title song of a film is named as the film
    heard = collections.Counter()
    for name, _, _, rank in found: heard[tuple(words(base_of(name)))] = max(heard[tuple(words(base_of(name)))], rank if rank != 100000 else 0)
    albums = [words(part) for x in found if ALBUM.search(x[2]) and not re.search(r"\bfrom\b", x[2], re.I) for part in re.split(r"[:(\[]| [-–] ", x[2])]
    # "Titanic (My Heart Will Go On)": the one that is heard more is the song.
    pairs = {}
    for name, *_ in found:
        both = re.match(r"(.+?)\s*(?:[\(\[]|\s[-–]\s|:\s)(.+?)[\)\]]?$", name)
        if both and re.search(r"[^\W\d]", both[2]) and holds(said, words(both[1])) and holds(said, words(both[2])) and heard[tuple(words(both[2]))] > heard[tuple(words(both[1]))] and not any(x[:len(words(both[2]))] == words(both[2]) and x[:len(words(both[1]))] != words(both[1]) for x in albums): sources.append(words(both[1])); pairs[name] = both[2].strip(" \"“”")
    parts = [words(x) for x in SPLIT.split(title)]; longer = [words(base_of(x[0])) for x in found]; longer = [x for x in longer if any(holds(part, x) for part in parts)]
    # "Star Wars - The Force Theme": what stands beside a theme or a soundtrack is the film.
    films = {tuple(part) for i, part in enumerate(parts) if any(re.search(r"\b(?:theme|main title)\b", " ".join(other)) for other in parts[i + 1:])} | set(SERIES)
    for name, artist, album, rank in found:
        source = FROM.search(name); base = pairs.get(name) or base_of(name); own = words(base)
        if not holds(said, own) or len("".join(own)) < 2 or re.fullmatch(r"\d+ years? old", " ".join(own)): continue
        # The film, the game or the series is not the song.
        if any(holds(s, own) for s in sources) or re.search(r"\b" + r"\W+".join(map(re.escape, own)) + r"\b\)?[^|/()\[\]\"“”]{0,14}\b(?:ost|op\d?|ed\d?|opening|ending|soundtrack|season)\b", unicodedata.normalize("NFKC", title).lower()): continue
        by = holds(said, words(artist)) and words(artist) != own; near = by or bool(source and holds(said, words(source[1]))) or (words(album) != own and len("".join(words(album))) > 3 and holds(said, words(album)))
        named = near; sure = near = near or not covers and bool(channel) and words(artist) == channel   # the player's own piece
        near = near or name in pairs and (covers or not OWN.search(title))
        whole = by or tuple(own) not in films and not any(x[:len(own)] == own for x in albums)
        if not (whole or film): continue
        if tuple(own) in MANY:
            if not (by or source and holds(said, words(source[1]))): continue
            if not by: base += " (" + source[1].strip(" \"“”") + ")"
        # "My Hometown" in "Spring in My Hometown", and what somebody made for the background.
        if not near and (not covers and OWN.search(title) and not re.search(r"\b(?:cover|arrangement|version)\b", title, re.I) or any(len(x) > len(own) and holds(x, own) and (heard[tuple(x)] >= 50000 or x[:len(own)] != own and x[0] not in ("the", "a", "an")) and not any(holds(x, words(y[1])) for y in found if words(y[1])) for x in longer)): continue
        # Deezer gives 100000 where it does not know; a sign of Korean or Japanese says more than a letter.
        letters = sum(1 + (c > "\u2e80") for c in "".join(own)); rank = 0 if rank == 100000 else rank
        if not near and not (rank >= 100000 and len(own) > 1 and letters > 7 or rank >= 300000 and letters > 3 and len(own) >= 0.5 * len(rest) or own[0][0] > "\u2e80" and letters > 5 and rank >= 20000): continue
        value = (whole, sure, by, rank)
        if best is None or value > best[0]: best = (value, base, artist.strip() if by and not holds(channel, words(artist)) else None, rank, named)
    if best and not best[2] and (covers or best[4]): best = (*best[:3], max([best[3]] + [x[3] for x in found if x[3] != 100000 and words(re.sub(r"\s*[\(\[].*$", "", x[0])) == words(best[1])]), best[4])
    if best and not best[0][0]:
        # Only the film was found: with it goes what else the title names.
        more = next((x for x in (re.sub(r"\s+", " ", re.sub(MORE.replace("|theme", ""), " ", asked(x), flags=re.I)).strip() for part in SPLIT.split(title) for x in part.split(",")) if len(x) > 3 and words(x) and 2 * len(set(words(x)) & set(words(best[1]))) < len(set(words(best[1]))) and not holds(channel, words(x)) and not re.search(r"[\u2e80-\uffef]", x) and words(x)[0] not in SERIES.values() and tuple(words(x)) not in MANY - {("theme",), ("main", "theme")}), None)
        if more: best = (best[0], f"{best[1]}: {more}", None, *best[3:])
    return best and best[1:]
def questions(title):
    """the whole title, then its parts, without what is no name"""
    out = [asked(title)]; parts = [re.sub(r"\s+", " ", re.sub(MORE, " ", asked(x), flags=re.I)).strip() for x in re.split(r"[|ㅣ\-–—/\[\](){}:~,\"“”‘「」『』【】]+", title)]
    # "Easy On Me", "Beautiful": a word that mostly tells how it is played may be the song's.
    first = re.sub(r"\s+", " ", re.sub(r"[^\w' ]+", " ", re.sub(r"#\S+|\b(?:piano|cover|tutorial|version|sheet|music|solo)\b", " ", re.split(r"[|(\[]| [-–] ", title)[0], flags=re.I))).strip()
    if re.match(r"(?:easy|hard|slow|fast|full|free|live|beautiful|epic|insane|relaxing|emotional|advanced)\b", first, re.I): parts.insert(0, first)
    both = " ".join(sorted({p for p in parts if len(p) > 2}, key=parts.index)[:2])
    for one in [both] + sorted({p for p in parts if len(p) > 2}, key=parts.index)[:4]:
        if one and one not in out: out.append(one)
    return [x for x in out if len(x) > 2]
LOCK, LAST = threading.Lock(), [0.0]
def answers(text):
    for attempt in range(6):
        with LOCK: time.sleep(max(0, LAST[0] + 0.125 - time.time())); LAST[0] = time.time()
        try:
            r = json.load(urllib.request.urlopen(urllib.request.Request("https://api.deezer.com/search?limit=10&q=" + urllib.parse.quote(text), headers={"User-Agent": "music-lookup/0.1"}), timeout=15))
            if r.get("error", {}).get("code") == 4: time.sleep(5); continue
            return [[x["title_short"], x["artist"]["name"], x["album"]["title"], x["rank"]] for x in r.get("data", [])]
        except Exception: time.sleep(3 * (attempt + 1))
    return []
def look(video, title, channel, old):
    found = list(old or [])
    for number, one in enumerate(questions(title)):
        if song(title, found, channel, False): break
        if number or old is None: found += [x for x in answers(one) if x not in found]
    # A title and nothing else: the player's own piece, if Deezer has one of this name by the player.
    named = song(title, found, channel)
    if named and not named[3] and len(words(asked(title))) <= len(words(named[0])) + 2: found += [x for x in answers(named[0] + " " + channel) if x not in found]
    return dict(id=video, asked=questions(title), found=found, done=True)
def main():
    """songs.py titles.json OUT.jsonl"""
    old = {}
    try: old = {x["id"]: x for x in map(json.loads, open(sys.argv[2]))}
    except FileNotFoundError: pass
    todo = [(v, own) for v, own in json.load(open(sys.argv[1])).items() if own and not old.get(v, {}).get("done")]
    with open(sys.argv[2], "a") as out, concurrent.futures.ThreadPoolExecutor(4) as pool:
        for x in pool.map(lambda one: look(one[0], one[1][0], one[1][1], old.get(one[0], {}).get("found")), todo): out.write(json.dumps(x, ensure_ascii=False) + "\n"); out.flush()
    print("done", len(todo))
if __name__ == "__main__": main()
