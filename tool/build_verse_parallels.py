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
  Short openings need extra overlap or a particularly distinctive word.
  Account for an opening waw when at least four more words agree.
* A passage elsewhere needs at least eight consecutive words, a shorter
  distinctive sequence or a substantial phrase with one changed word.
  Explicitly checked pairs cover a few inflections and spelling variants.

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
# Reviewed against both sides of each source passage. A different spelling
# or inflection must still be visible to the reader. Do not globally merge
# consonants, strip pronouns or suppress a difference to recover these.
REVIEWED = {
    ((2, 126), (14, 35)),  # Ibrahim, "this city" and "this a city"
    ((2, 65), (7, 166)),   # the closing words concerning the Sabbath
    ((6, 151), (17, 31)),  # poverty, provision and the order of the pronouns
    ((7, 123), (20, 71)),  # Pharaoh's question with different pronouns
    ((7, 123), (26, 49)),
}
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

        rare_opening = (sum(map(len, a[:prefix])) >= 14 and
                        any(frequency[t] <= 5 for t in a[:prefix]))
        if ((prefix >= 5 or 2 * shared >= short or rare_opening) and
                substantive(a[:prefix])):
            return (1, 2 * prefix, shared / long)
        # A leading conjunction can introduce the same extended opening
        # (3:42 / 3:45). Never remove that letter from the displayed diff.
        if short >= 5 and (a[0] == 'و' + b[0] or b[0] == 'و' + a[0]):
            n = 1
            while n < short and a[n] == b[n]:
                n += 1
            if n >= 5:
                return (1, 2 * (n - 1), shared / long)
        if shared < 4:
            return None

        blocks = SequenceMatcher(None, a, b, autojunk=False).get_matching_blocks()
        longest = max(block.size for block in blocks)
        if (x, y) in REVIEWED and longest >= 3 and shared >= 4:
            return (1, longest, shared / long)
        for start, _, length in blocks:
            if length < 5 or 3 * shared < short:
                continue
            rare = sum(frequency[t] <= 40 for t in set(a[start:start + length]))
            if rare >= (2 if length >= 6 else 3):
                return (1, longest, shared / long)
        if 2 * shared < short:
            return None
        if longest >= 8:
            return (1, longest, shared / long)
        # A conjunction plus a repeated ending, as in 82:17 and 82:18.
        if longest >= 4 and longest >= short - 1 and long <= short + 1:
            return (2, shared / long, longest - 1)
        # Require a substantial overlap on both sides of the changed word.
        # In 14:34 / 16:18 even the spelling of نعمت / نعمة must stay distinct.
        for left, right in zip(blocks, blocks[1:]):
            if min(left.size, right.size) < 2 or left.size + right.size < 6:
                continue
            if (right.a - left.a != left.size + 1 or
                    right.b - left.b != left.size + 1):
                continue
            common = a[left.a:right.a-1] + a[right.a:right.a+right.size]
            if sum(frequency[t] <= 100 for t in set(common)) >= 2:
                return (1, len(common), shared / long)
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
