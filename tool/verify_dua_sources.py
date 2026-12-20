"""Compare the dua references to pinned copies listed in docs/dua-sources.md.

The Uthmani source is checked in test_build_verse_parallels.py. No normalised
text from either check is ever written back or shown to readers.
"""
import argparse
import json
from pathlib import Path
import re
import unicodedata

from read_quran_passages import BOUNDARIES, read


REFERENCES = [
    f'{surah}:{n}'
    for surah, first, _, last in BOUNDARIES
    for n in range(first, last + 1)
]
TRANSLATIONS = Path(__file__).resolve().parents[1] / 'assets' / 'translations'


def nastaliq(text):
    # Ignore printed verse numbers (including inside Al-Fatiha 1:7), joining
    # controls and pause marks. Preserve vowels and hamzas.
    text = re.sub(
        r'[\u034f\u0615\u0617\u0660-\u0669\u06d6\u06d9\u06da\u06dd'
        r'\u08d5-\u08d7\u08dd\u08df\u08e2\u202e]', '', text,
    )
    # Map the hamza spelling in 28:21 and equivalent madd and small mim signs.
    text = (text.replace('ى\u0655', 'ئ').replace('\u089c', '\u0653')
            .replace('\u0658', '\u0653').replace('\u06e2', '\u06e3'))
    return ' '.join(unicodedata.normalize('NFC', text).split())


def rows(path):
    # Split only on actual line endings. U+0085 is present in some notes.
    result = {}
    for line in path.read_text(encoding='utf-8').split('\n'):
        if '|' in line:
            s, n, _ = line.split('|', 2)
            result[f'{s}:{n}'] = line
    return result


def compare(name, local, external):
    mismatch = [k for k in REFERENCES if local[k] != external[k]]
    if mismatch:
        raise ValueError(f'{name} differs at {", ".join(mismatch)}')
    print(f'{name} matched {len(REFERENCES)} ayahs')


def verify(folder):
    source = json.loads((folder / 'hafs-nastaliq.json').read_text(encoding='utf-8'))
    mirror = {
        f"{v['chapter']}:{v['verse']}": v['text']
        for chapter in source.values() for v in chapter
    }
    local = read('indopak')
    compare('indopak', {k: nastaliq(local[k]) for k in REFERENCES},
            {k: nastaliq(mirror[k]) for k in REFERENCES})
    for name in ['en.sahih', 'en.pickthall', 'en.hilali', 'en.transliteration',
                 'hi.farooq', 'ur.jalandhry']:
        filename = name + '.txt'
        compare(name, rows(TRANSLATIONS / filename), rows(folder / filename))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path, help='Directory of reference snapshots')
    verify(parser.parse_args().folder)
