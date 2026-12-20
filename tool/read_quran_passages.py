"""Supply real texts and independently reviewed dua boundaries to the Dart audit.

Run flutter test --no-pub tool/quran_passages_test.dart from the repo root.
Only the reference index ships with the app. No corpus dump is written.
"""
from contextlib import closing
import csv
import hashlib
import json
from pathlib import Path
import re
import sqlite3

from build_verse_parallels import ASSETS, words

# The reference audit is independent of the Flutter catalogue and its order.
# Positions count lexical words from one. A blank end means the whole suffix.
with Path(__file__).with_name('dua_passages.csv').open(encoding='utf-8') as file:
    rows = csv.reader(file)
    next(rows)
    BOUNDARIES = [tuple(int(x) if x else None for x in row) for row in rows]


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
    for s, a, b, first, word, last, stop in BOUNDARIES:
        key = f'{s}:{a}' if a == b else f'{s}:{a}–{b}'
        full = [verses[f'{s}:{n}'] for n in range(a, b + 1)]
        excerpt = []
        for n in range(first, last + 1):
            verse = verses[f'{s}:{n}']
            tokens = [m for m in re.finditer(r'\S+', verse)
                      if any(c.isalpha() for c in m.group())]
            left = tokens[word - 1].start() if n == first and word > 1 else 0
            right = tokens[stop - 1].end() if n == last and stop else len(verse)
            if left >= right:
                raise ValueError(f'Empty selection in {key}')
            excerpt.append(verse[left:right])
        output[key] = [first, full, excerpt]
    return output


if __name__ == '__main__':
    uthmani = read('uthmani')
    reviewed = [passages(uthmani), passages(read('indopak'))]
    snapshot = json.dumps(reviewed, separators=(',', ':'), sort_keys=True)
    if hashlib.sha256(snapshot.encode('ascii')).hexdigest() != 'e4404c86ee66da149612b4a52a51a76a673ed1fc7fd7d920ce12653456effc2a':
        raise ValueError('Recheck both scripts and the boundaries of all 139 passages')
    print(json.dumps({
        'duas': reviewed,
        'verses': {k: [v, words(v)] for k, v in uthmani.items()},
    }))
