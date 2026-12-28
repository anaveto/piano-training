#!/usr/bin/env python3
"""Which song a video plays: what Deezer finds under the video's title, ten answers each, 8 requests a second at the most. make.py takes the one that the title names.
   songs.py titles.json OUT.jsonl"""
import concurrent.futures, json, re, sys, threading, time, unicodedata, urllib.parse, urllib.request
NOISE = r"\b(?:piano|cover(?:ed)?|tutorial|synthesia|sheets?|music sheets?|sheet ?music|score|midi|solo|version|ver|arr(?:angement|anged)?|performance|instrumental|karaoke|official|video|audio|live|hd|4k|easy|hard|advanced|beginner|intermediate|free|download|pdf|how to play|by ear|full|slow|fast|insane|epic|emotional|beautiful|relaxing|mv|ost|op|ed|bgm|작곡|편곡|연주|피아노|커버|악보|楽譜|ピアノ|弾いてみた|鋼琴|钢琴)\b"
def asked(title):
    title = re.sub(r"#\S+|[\U0001F000-\U0001FAFF\u2600-\u27BF]", " ", title); title = re.sub(NOISE, " ", title, flags=re.I)
    return re.sub(r"\s+", " ", re.sub(r"[^\w' ]+", " ", title)).strip()[:80]
# Songs and singers under the name they have in Latin letters; nothing: no song.
LATIN = {"アイドル": "Idol", "마법의 성 Magic Castle": "Magic Castle", "群青": "Gunjo", "시작": "Start Over", "그대라는 시": "All About You", "버퍼링 Glitch Mode": "Glitch Mode", "너에게 난 나에게 넌": "Me to You, You to Me", "서른 즈음에": "Around Thirty", "紅蓮華": "Gurenge", "いとしのエリー": "Itoshi no Ellie",
         "그대 내맘에 들어오면은": "When You Come into My Heart", "靴の花火": "Kutsu no Hanabi", "잠 못 드는 밤 비는 내리고": "Sleepless Rainy Night", "絆ノ奇跡": "Kizuna no Kiseki", "悪魔の子": "Akuma no Ko", "涙そうそう": "Nada Sousou", "打上花火": "Uchiage Hanabi", "사랑은 늘 도망가": "Love Always Runs Away", "인생의 회전목마": "Merry-Go-Round of Life",
         "前前前世": "Zenzenzense", "홍연": "Red Ties", "향기로운 추억": "Fragrant Memories", "すずめ feat.十明": "Suzume", "見上げてごらん夜の星を": "Miagete Goran Yoru no Hoshi wo", "どんなときも": "Donna Toki mo", "カエルの歌": "Kaeru no Uta", "水平線": "Suiheisen", "탄지로의 노래": "Kamado Tanjiro no Uta", "天官赐福": "Hong Jue", "花に亡霊": "Hana ni Bourei",
         "浜辺の歌": "Hamabe no Uta", "赤とんぼ": "Akatombo", "너를 태우고": "Carrying You", "お気に召すまま": "Okinimesu mama", "チューリップ": None, "언제나 몇번이라도": "Always with Me", "바다가 보이는 마을": "A Town with an Ocean View", "春よ来い": "Haru yo Koi", "브레이브걸스": "Brave Girls", "サザンオールスターズ": "Southern All Stars", "ヨルシカ": "Yorushika", "이문세": "Lee Moon-sae", "안예은": "Ahn Ye-eun", "조정석": "Cho Jung-seok"}
def words(text): return re.findall(r"\w+", "".join(c for c in unicodedata.normalize("NFKD", unicodedata.normalize("NFKC", text).lower().replace("&", " and ").replace("'", "").replace("’", "")) if not unicodedata.combining(c)))
def holds(all_, some): return bool(some) and any(all_[i:i + len(some)] == some for i in range(len(all_) - len(some) + 1))
FROM = re.compile(r"[\(\[](?:theme )?(?:from|de|aus) (.+?)[\)\]]", re.I)
def song(title, found, channel=""):
    """(song, artist or nothing, how much it is heard) that a video's title names among Deezer's answers, or nothing. Sure where the artist, the film or the game stands in the title, too; else only for a much heard song of a name long enough."""
    said, best, rest, channel = words(title), None, words(asked(title)), words(channel); sources = [words(m[1]) for x in found + [[title]] for m in [FROM.search(x[0])] if m]
    for name, artist, album, rank in found:
        source = FROM.search(name); base = re.sub(r"\s*[\(\[].*$|\s+[-–] (?:from|theme|main|live|remaster|single|radio|piano|instrumental).*$", "", name, flags=re.I).strip(" \"“”"); own = words(base)
        if not holds(said, own) or len("".join(own)) < 2: continue
        # The film, the game or the series is not the song.
        if any(holds(s, own) for s in sources) or re.search(r"\b" + r"\W+".join(map(re.escape, own)) + r"\b\)?[^|/()\[\]\"“”]{0,14}\b(?:ost|op\d?|ed\d?|opening|ending|soundtrack|season)\b", unicodedata.normalize("NFKC", title).lower()): continue
        by = holds(said, words(artist)) and words(artist) != own; near = by or bool(source and holds(said, words(source[1]))) or (words(album) != own and len("".join(words(album))) > 3 and holds(said, words(album)))
        # Deezer gives 100000 where it does not know; a sign of Korean or Japanese says more than a letter.
        letters = sum(1 + (c > "\u2e80") for c in "".join(own)); rank = 0 if rank == 100000 else rank
        if not near and not (rank >= 100000 and len(own) > 1 and letters > 7 or rank >= 300000 and letters > 3 and len(own) >= 0.5 * len(rest) or own[0][0] > "\u2e80" and letters > 5 and rank >= 20000): continue
        value = (near, by, rank)
        if best is None or value > best[0]: best = (value, base, artist.strip() if by and not holds(channel, words(artist)) else None, rank)
    if best and not best[2]: best = (*best[:3], max([best[3]] + [x[3] for x in found if x[3] != 100000 and words(re.sub(r"\s*[\(\[].*$", "", x[0])) == words(best[1])]))
    return best and best[1:]
MORE = r"\b(?:jazz|ballad|medium|level|bossa ?nova|swing|ragtime|kpop|k pop|pop|ccm|acoustic|original|key|tempo|mr|new ?age|sad|calm|music|theme|lyrics|cover by.*|by .*|feat.*|from .*)\b"
def questions(title):
    """the whole title, then its parts, without what is no name"""
    out = [asked(title)]; parts = [re.sub(r"\s+", " ", re.sub(MORE, " ", asked(x), flags=re.I)).strip() for x in re.split(r"[|ㅣ\-–—/\[\](){}:~,\"“”‘「」『』【】]+", title)]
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
        if song(title, found, channel): break
        if number or old is None: found += [x for x in answers(one) if x not in found]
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
