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


REFERENCES = sorted({
    f'{surah}:{n}'
    for surah, first, last, *_ in BOUNDARIES
    for n in range(first, last + 1)
})
TRANSLATIONS = Path(__file__).resolve().parents[1] / 'assets' / 'translations'


def verify_catalogue(files):
    """Read the captured reference fragments as plain text, without running SQL."""
    captured = set()
    for path in files:
        captured.update(re.findall(
            r"/duas/[\w-]+#(\d+:\d+(?:-\d+)?)'", path.read_text(encoding='utf-8')
        ))
    selected = {
        f'{s}:{a}' if a == b else f'{s}:{a}-{b}' for s, a, b, *_ in BOUNDARIES
    }
    if len(selected) != len(BOUNDARIES) or selected != captured:
        raise ValueError(f'Recheck ranges. Missing {sorted(captured - selected)}, '
                         f'extra {sorted(selected - captured)}, '
                         f'duplicates {len(BOUNDARIES) - len(selected)}')
    print(f'Catalogue matched all {len(selected)} distinct passage ranges')


def nastaliq(text):
    # Ignore printed verse numbers (including inside Al-Fatiha 1:7), joining
    # controls and pause marks. Preserve vowels and hamzas.
    text = re.sub(
        r'[\u034f\u0614\u0615\u0617\u0660-\u0669\u06d6\u06d8-\u06db\u06dd'
        r'\u08d5-\u08d7\u08dd-\u08df\u08e2\u202e]', '', text,
    )
    # Equivalent hamza carriers, madd, small mim and joining signs.
    text = (text.replace('ى\u0655', 'ئ').replace('ـ\u0655', 'ئ')
            .replace('ـ', '').replace('\u089c', '\u0653')
            .replace('\u0658', '\u0653').replace('\u06e2', '\u06e3')
            .replace('\u06ed', '\u06e3').replace('\u08d9', '\u0650\u06e8'))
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
    # Report known differences separately. Never discard a shadda or
    # collapse an alif or a word boundary throughout the comparison.
    local_text = {k: nastaliq(local[k]) for k in REFERENCES}
    external_text = {k: nastaliq(mirror[k]) for k in REFERENCES}
    variants = {
        '37:125': ('الْخَالِقِيْنَ', 'الْخٰلِقِيْنَ'),
        '37:130': ('اِلْيَاسِيْنَ', 'اِلْ يَاسِيْنَ'),
        '97:4': (' مِنْ كُلِّ', ' مِّنْ كُلِّ'),
    }
    for key, (bundled, other) in variants.items():
        if (bundled not in local_text[key] or other not in external_text[key]
                or local_text[key].replace(bundled, other, 1) != external_text[key]):
            raise ValueError(f'Review the Indo-Pak variant at {key}')
    unexpected = [k for k in REFERENCES if k not in variants
                  and local_text[k] != external_text[k]]
    if unexpected:
        raise ValueError(f'Unexpected Indo-Pak differences at {", ".join(unexpected)}')
    print(f'Indo-Pak matched {len(REFERENCES) - len(variants)} ayahs, '
          f'with reviewed differences at {", ".join(variants)}')
    for name in ['en.sahih', 'en.pickthall', 'en.hilali', 'en.transliteration',
                 'hi.farooq', 'ur.jalandhry']:
        filename = name + '.txt'
        compare(name, rows(TRANSLATIONS / filename), rows(folder / filename))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path, help='Directory of reference snapshots')
    parser.add_argument('--catalogue', nargs='+', type=Path,
                        help='Optional plain-text imports with passage references')
    args = parser.parse_args()
    if args.catalogue:
        verify_catalogue(args.catalogue)
    verify(args.folder)
