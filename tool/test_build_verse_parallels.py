"""Run with `python3 tool/test_build_verse_parallels.py`."""

import json
import unittest

from build_verse_parallels import OUTPUT, build, load_verses, reference, serialize, words


class VerseParallelsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.verses = load_verses()
        cls.index = json.loads(OUTPUT.read_bytes())

    def test_asset_rebuild_is_byte_identical_even_with_reversed_input(self):
        regenerated = build(dict(reversed(self.verses.items())))
        self.assertEqual(serialize(regenerated).encode('ascii'), OUTPUT.read_bytes())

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
            self.assertTrue(1 <= len(matches) <= 6)
            self.assertEqual(len(matches), len(set(matches)))
            self.assertNotIn(source, matches)
            s, a = by_ref[source]
            for target in matches:
                t, b = by_ref[target]
                if self.verses[s, a] == self.verses[t, b]:
                    # Neither reference can point past the end of a surah.
                    self.assertNotEqual(self.verses[s, a + 1], self.verses[t, b + 1])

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

    def test_repeated_passage_matches_at_the_fork_only(self):
        self.assertNotIn('26:32', self.index.get('7:107', []))
        self.assertIn('26:33', self.index['7:108'])
        self.assertNotIn('56:96', self.index.get('56:74', []))
        self.assertEqual(self.index['109:3'], ['109:5'])
        self.assertEqual(len(self.index['55:13']), 6)
        self.assertEqual(self.index['55:13'][0], '55:16')
        self.assertEqual(self.index['55:77'][0], '55:75')

    def test_frequent_openings_and_isolated_letters_are_insufficient(self):
        self.assertNotIn('2:264', self.index.get('2:104', []))
        self.assertNotIn('2:153', self.index.get('2:104', []))
        self.assertNotIn('2:1', self.index)


if __name__ == '__main__':
    unittest.main()
