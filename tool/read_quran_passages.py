"""Supply real texts and independently reviewed dua boundaries to the Dart audit.

Run flutter test --no-pub tool/quran_passages_test.dart from the repo root.
Only the reference index ships with the app. No corpus dump is written.
"""
from contextlib import closing
import hashlib
import json
import sqlite3

from build_verse_parallels import ASSETS, words

# surah, first ayah, first lexical word (one-based), inclusive final ayah.
# Verified against both scripts. See docs/quranic-duas-and-parallels.md.
BOUNDARIES = [
    (1, 5, 1, 7), (3, 8, 1, 8), (18, 10, 7, 10), (20, 114, 15, 114),
    (20, 25, 2, 28), (2, 286, 13, 286), (28, 24, 8, 24), (7, 126, 11, 126),
    (17, 24, 8, 24), (25, 74, 3, 74), (3, 38, 6, 38), (14, 40, 1, 41),
    (7, 23, 2, 23), (21, 87, 15, 87), (23, 118, 2, 118), (59, 10, 6, 10),
    (113, 1, 1, 5), (114, 1, 1, 6), (23, 97, 2, 98), (28, 21, 6, 21),
    (2, 201, 4, 201), (27, 19, 6, 19), (2, 127, 8, 127), (26, 83, 1, 83),
]


def read(script):
    db = (ASSETS / f'{script}.db').as_uri()
    with closing(sqlite3.connect(db + '?mode=ro', uri=True)) as source:
        rows = source.execute('SELECT surah, ayah, verse_key, text FROM verses')
        verses = {}
        for s, n, key, text in rows:
            if key != f'{s}:{n}' or key in verses or not text.strip():
                raise ValueError(f'Invalid {script} verse {s}:{n}')
            verses[key] = text
        if len(verses) != 6236:
            raise ValueError(f'Incomplete {script} database')
        return verses


def passages(verses):
    output = {}
    for s, a, word, end in BOUNDARIES:
        key = f'{s}:{a}'
        full = [verses[f'{s}:{n}'] for n in range(a, end + 1)]
        # Ignore standalone ornaments. Keep spacing, marks and printed numbers
        # on the exact source suffix, never reassemble text from word tokens.
        lexical = [t for t in full[0].split() if any(c.isalpha() for c in t)]
        start = 0
        if word > 1:
            for token in lexical[:word - 1]:
                start = full[0].index(token, start) + len(token)
            start = full[0].index(lexical[word - 1], start)
        output[key] = [word, full, full[0][start:]]
    return output


if __name__ == '__main__':
    uthmani = read('uthmani')
    reviewed = [passages(uthmani), passages(read('indopak'))]
    snapshot = json.dumps(reviewed, separators=(',', ':'), sort_keys=True)
    if hashlib.sha256(snapshot.encode('ascii')).hexdigest() != 'ec6c1329caa6fae288480b4339260b37b1cfb92c99585e36da50933e40430e63':
        raise ValueError('Recheck both scripts and the boundaries of all 24 duas')
    print(json.dumps({
        'duas': reviewed,
        'verses': {k: [v, words(v)] for k, v in uthmani.items()},
    }))
