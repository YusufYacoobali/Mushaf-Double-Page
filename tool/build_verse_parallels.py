"""Generate a reference-only memorisation aid from the bundled Uthmani edition.

Run `python3 tool/build_verse_parallels.py` from the project root. These are
textual similarities only. The reader must always display original scripture.

* Whole repeats (at least two words) need two different next ayahs, both
  within their own surah. A shared run of verses only matches at its fork.
* Close variants need 70% word overlap against the longer verse and enough
  adjacent matches to support one changed word, or multiple shared phrases
  in a longer verse. This permits reordered phrases as in 2:58 and 7:161.
* A shared opening needs at least three words. For three or four, reject
  generic greetings and short fragments by checking length, frequency of the
  whole opening and how many of its words are distinctive in the corpus.
* A common passage elsewhere must contain at least eight consecutive words
  and the pair must share at least half the words of the shorter verse.

Rank whole repeats first, then close variants, then shared passages. An
opening gets twice the weight of an internal match of the same length. Ties
favor nearby ayahs to spread out suggestions for long series of refrains.
This is a heuristic for recall practice.
"""

from collections import Counter, defaultdict
from contextlib import closing
from difflib import SequenceMatcher
import json
from pathlib import Path
import re
import sqlite3


ASSETS = Path(__file__).resolve().parents[1] / 'assets' / 'arabic-text'
SOURCE = ASSETS / 'uthmani.db'
OUTPUT = ASSETS / 'verse_parallels.json'
LIMIT = 6
# Ignore tatweel, vowel marks, recitation signs and standalone ornaments.
# Keep consonants, including a hamza carried on a tatweel (U+0654).
MARKS = re.compile(r'[\u0640\u064b-\u0653\u0670\u06d6-\u06ed]')


def words(text):
    plain = MARKS.sub('', text).replace('\u0654', 'ء').replace('ٱ', 'ا')
    return tuple(plain.split())


def reference(key):
    return '%d:%d' % key


def load_verses():
    verses = {}
    with closing(sqlite3.connect(SOURCE.as_uri() + '?mode=ro', uri=True)) as db:
        for surah, ayah, ref, text in db.execute(
            'SELECT surah, ayah, verse_key, text FROM verses ORDER BY surah, ayah'
        ):
            key = surah, ayah
            tokens = words(text)
            if not tokens or key in verses or ref != reference(key):
                raise ValueError(f'Invalid verse at {key}')
            verses[key] = tokens
    counts = Counter(s for s, _ in verses)
    if (len(verses) != 6236 or set(counts) != set(range(1, 115))
            or any(not 1 <= a <= counts[s] for s, a in verses)):
        raise ValueError('Expected all 6,236 ayahs of all 114 surahs')
    return verses


def build(verses):
    frequency = Counter(word for v in verses.values() for word in set(v))
    openings = Counter(v[:n] for v in verses.values() for n in (3, 4) if len(v) >= n)
    terms = {key: Counter(v) for key, v in verses.items()}
    pairs = {key: Counter(zip(v, v[1:])) for key, v in verses.items()}

    def substantive(prefix):
        if len(prefix) >= 5:
            return True
        return (
            len(prefix) >= 3
            and sum(map(len, prefix)) >= 10
            and openings[prefix] <= (4 if len(prefix) == 3 else 6)
            and sum(frequency[t] <= 100 for t in set(prefix)) >= 2
        )

    def score(x, y):
        a, b = verses[x], verses[y]
        if a == b:
            next_a, next_b = (verses.get((s, i + 1)) for s, i in (x, y))
            if next_a and next_b and next_a != next_b:
                return (3, 0, 0)
            return None

        short, long = sorted((len(a), len(b)))
        prefix = 0
        while prefix < short and a[prefix] == b[prefix]:
            prefix += 1
        # Multisets count each word only as many times as it occurs on both sides.
        shared = sum((terms[x] & terms[y]).values())
        if short >= 4 and 10 * shared >= 7 * long:
            adjacent = sum((pairs[x] & pairs[y]).values())
            if adjacent >= long - 3 or (shared >= 8 and 3 * adjacent >= long):
                return (2, shared / long, adjacent)

        if substantive(a[:prefix]):
            return (1, 2 * prefix, shared / long)
        if shared >= 8 and 2 * shared >= short:
            match = SequenceMatcher(None, a, b, autojunk=False).find_longest_match()
            if match.size >= 8:
                return (1, match.size, shared / long)
        return None

    # Every qualifying match has an adjacent word pair. Indexing pairs also
    # excludes isolated letters and avoids comparing all 19 million pairs.
    seen = defaultdict(list)
    ranked = defaultdict(list)
    for key in sorted(verses):
        candidates = set()
        for pair in pairs[key]:
            candidates.update(seen[pair])
            seen[pair].append(key)
        for other in candidates:
            strength = score(other, key)
            if strength:
                ranked[key].append((strength, other))
                ranked[other].append((strength, key))

    result = {}
    for key in sorted(ranked):
        surah, ayah = key

        def rank(item):
            strength, (s, a) = item
            return strength, -abs(s - surah), -abs(a - ayah), -s, -a

        best = sorted(ranked[key], key=rank, reverse=True)[:LIMIT]
        result[reference(key)] = [reference(other) for _, other in best]
    return result


def serialize(index):
    return json.dumps(index, separators=(',', ':')) + '\n'


if __name__ == '__main__':
    index = build(load_verses())
    OUTPUT.write_bytes(serialize(index).encode('ascii'))
    print(f'{len(index)} ayahs, {sum(map(len, index.values()))} suggestions')
