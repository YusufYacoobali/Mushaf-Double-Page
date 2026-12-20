"""Run with `python3 tool/test_build_verse_parallels.py`."""

import hashlib
import json
import os
from pathlib import Path
import unittest

from read_quran_passages import read

from build_verse_parallels import OUTPUT, REVIEWED, build, load_verses, reference, serialize, words


class VerseParallelsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.verses = load_verses()
        cls.index = json.loads(OUTPUT.read_bytes())

    def test_asset_rebuild_is_byte_identical_even_with_reversed_input(self):
        regenerated = build(dict(reversed(self.verses.items())))
        self.assertEqual(serialize(regenerated).encode('ascii'), OUTPUT.read_bytes())

    def test_vocalised_text_against_tanzil_uthmani(self):
        # Independent of the matching code. Retain vowels and attached signs,
        # including the small seen in 2:245 and 7:69. Check every reference.
        signs = set('ۖۗۘۙۚۛۜ۞۩')

        def vocalised(text):
            return ' '.join(w for w in text.replace('ـ', '').split() if w not in signs)

        actual = {k: vocalised(v) for k, v in read('uthmani').items()}
        # Optionally compare each verse to the pinned third-party snapshot.
        # The reference-derived digest below runs offline on every invocation.
        snapshot = os.environ.get('TANZIL_UTHMANI_JSON')
        if snapshot:
            raw = Path(snapshot).read_bytes()
            self.assertEqual(hashlib.sha256(raw).hexdigest(),
                             'adaebb377c60eba1bab6ef652959c7a0b4ccb4d0ca42145945c14ecdbeb4b761')
            expected = {}
            for chapter in json.loads(raw).values():
                for row in chapter:
                    s, a = row['chapter'], row['verse']
                    ref = reference((s, a))
                    self.assertNotIn(ref, expected)
                    text = row['text']
                    # Tanzil prefixes an unnumbered basmala to 112 first ayahs.
                    if a == 1 and s not in (1, 9):
                        *prefix, text = text.split(maxsplit=4)
                        basmala = 'بِّسْمِ' if s in (95, 97) else 'بِسْمِ'
                        self.assertEqual(prefix, [basmala, 'ٱللَّهِ', 'ٱلرَّحْمَٰنِ', 'ٱلرَّحِيمِ'])
                    expected[ref] = vocalised(text)
                    self.assertEqual(actual[ref], expected[ref], ref)
            self.assertEqual(expected.keys(), actual.keys())
        # See docs/similar-ayah-sources.md before updating this fixture.
        data = json.dumps(actual, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
        self.assertEqual(hashlib.sha256(data.encode()).hexdigest(),
                         '3a5f57d29542fd4763bafdb26f88f208168cd3ccea0f9589d527948ec4653ce7')

    def test_matching_ignores_marks_but_preserves_consonants_and_hamza(self):
        self.assertEqual(words('۞ ٱلْـبَابَ ۚ  ۩'), ('الباب',))
        self.assertEqual(words('ـَٔ'), ('ء',))
        self.assertNotEqual(words('أ'), words('ا'))
        self.assertNotEqual(words('ة'), words('ه'))

    def test_reference_only_and_whole_repeats_have_different_continuations(self):
        by_ref = {reference(k): k for k in self.verses}
        self.assertEqual(len(by_ref), 6236)
        self.assertGreater(len(self.index), 1000)
        for source, matches in self.index.items():
            self.assertIsInstance(matches, list)
            self.assertTrue(matches)
            self.assertEqual(len(matches), len(set(matches)))
            self.assertNotIn(source, matches)
            s, a = by_ref[source]
            for target in matches:
                self.assertIn(source, self.index[target])
                t, b = by_ref[target]
                if self.verses[s, a] == self.verses[t, b]:
                    # Neither reference can point past the end of a surah.
                    self.assertNotEqual(self.verses[s, a + 1], self.verses[t, b + 1])
                else:
                    # An independent minimum, even for manually reviewed links.
                    # Some short verses have one changed word in the middle.
                    x, y = self.verses[s, a], self.verses[t, b]
                    if len(x) == len(y) == 4 and sum(i != j for i, j in zip(x, y)) == 1:
                        continue
                    triples = set(zip(x, x[1:], x[2:]))
                    self.assertTrue(triples.intersection(zip(y, y[1:], y[2:])),
                                    f'No shared phrase in {source} and {target}')

    def test_repeats_do_not_hide_a_vowel_or_inflection_change(self):
        texts = read('uthmani')
        # Compare the actual vocalised strings. Removing all harakat here
        # could silently admit two words pronounced differently.
        reviewed = {
            ('2:162', '3:88'), ('11:110', '41:45'), ('16:55', '30:34'),
            ('15:5', '23:43'), ('79:33', '80:32'),
        }

        def strip_recitation_marks(text):
            # Three pairs differ at a pause. Two have an initial shadda
            # on mim when read in connection with the preceding verse.
            if text.startswith('مَّ'):
                text = text.replace('مَّ', 'مَ', 1)
            return ' '.join(w for w in text.split() if w not in {'ۖ', 'ۗ', 'ۚ'})

        differences = set()
        for source, matches in self.index.items():
            for target in matches:
                a, b = texts[source], texts[target]
                if a == b or words(a) != words(b):
                    continue
                differences.add(tuple(sorted((source, target))))
                self.assertEqual(strip_recitation_marks(a), strip_recitation_marks(b))
        self.assertEqual(differences, reviewed)

    def test_openings_variants_and_rearranged_phrases(self):
        for source, target in (
            ('2:255', '3:2'),    # one ayah continues beyond the other
            ('2:48', '2:123'),   # long shared opening
            ('2:58', '7:161'),   # shared phrases in a different order
            ('2:60', '7:160'),   # long internal passage
            ('7:112', '26:37'),  # a single changed word
            ('18:72', '18:75'),  # an inserted word
            ('113:1', '114:1'),  # short opening, different final word
        ):
            with self.subTest(source=source):
                self.assertEqual(self.index[source][0], target)
                self.assertIn(source, self.index[target])

    def test_common_recall_traps_are_reachable_from_either_side(self):
        for first, second in sorted(REVIEWED) + [
            ((3, 42), (3, 45)), ((82, 17), (82, 18)),
            ((2, 34), (7, 11)), ((3, 133), (57, 21)),
            ((14, 34), (16, 18)), ((39, 71), (39, 73)),
            ((3, 185), (21, 35)), ((4, 82), (47, 24)),
            ((7, 188), (10, 49)), ((4, 124), (16, 97)),
        ]:
            x, y = reference(first), reference(second)
            with self.subTest(source=x, target=y):
                self.assertIn(y, self.index[x])
                self.assertIn(x, self.index[y])

    def test_repeated_passage_matches_at_the_fork_only(self):
        self.assertNotIn('26:32', self.index.get('7:107', []))
        self.assertIn('26:33', self.index['7:108'])
        self.assertNotIn('56:96', self.index.get('56:74', []))
        self.assertEqual(self.index['109:3'], ['109:5'])
        # The refrain occurs 31 times. Every occurrence has 30 alternatives.
        self.assertEqual(len(self.index['55:13']), 30)
        self.assertEqual(self.index['55:13'][0], '55:16')
        self.assertEqual(self.index['55:77'][0], '55:75')

    def test_frequent_openings_and_isolated_letters_are_insufficient(self):
        self.assertNotIn('2:264', self.index.get('2:104', []))
        self.assertNotIn('2:153', self.index.get('2:104', []))
        self.assertNotIn('2:1', self.index)
        self.assertNotIn('66:11', self.index.get('16:76', []))
        self.assertNotIn('7:175', self.index.get('10:71', []))
        self.assertNotIn('60:1', self.index.get('5:12', []))


if __name__ == '__main__':
    unittest.main()
