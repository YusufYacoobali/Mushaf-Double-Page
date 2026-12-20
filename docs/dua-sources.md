# Quranic dua source checks

The [passage notes](quranic-duas-and-parallels.md#dua-selection) describe
the selection and the [audit fixture](../tool/dua_passages.csv) records each
range and its excerpt. The list was checked against the reference fragments
in the three 13 October 2026 imports (004a, 004b, 004c) at commit
`0d7cf9bca5f140366617c752d82bc3cc4df576e6` of `saifulkhaliq/doa-ai`.
These are a third-party snapshot. Later changes to the live collection and
the site's exact word highlights are unverified. The app uses its own titles,
grouping, excerpt choices and bundled editions. It makes no external request.

## Arabic

The app displays text from the reader’s own Arabic databases. The checks below
compare the 256 referenced ayahs to public snapshots. They leave the
displayed text unchanged.

- **Uthmani** uses the same [Tanzil check](similar-ayah-sources.md) as Similar
  ayahs. It covers all 6,236 ayahs, including both complete refuge surahs.
- **Indo-Pak** was compared with the
  [Quranpedia Hafs Nastaliq snapshot](https://github.com/risan/quran-json/blob/6523a9ad3b73bb7e8cb3a9cdf0ea774b8bab3123/data/quranpedia/hafs-nastaliq.json).
  The check preserves vowels and hamzas. It accounts for printed verse
  markers, pause signs, joining controls, spacing and different encodings of
  madd, the small mim and the hamza in 28:21. The Al-Fatiha reference numbers
  count the Bismillah as 1:1 even when the printed numbers differ.
  After accounting for signs and character encodings, 253 ayahs matched.
  Three differences are checked explicitly. In 37:125 the app uses a full
  alif where the snapshot uses a superscript alif. In 37:130 the app joins
  the two printed parts of the name. In 97:4 the app marks a pause after
  **رَبِّهِمْ** and has no shadda on the next mim. A separate copy of QUL
  IndoPak Nastaleeq (resource 89) also uses the full alif and the pause
  without shadda, and prints the name in 37:130 with a space.

## Translations and transliteration

The file headers credit [Tanzil](https://tanzil.net/trans/). The 256 complete
source records in each of the six bundled files exactly matched the corresponding
rows in a [fixed copy of those editions](https://github.com/app-furqan/quran_translations/tree/5a5ba89e550a95f1ca94585b90398e5165346bb4/translations).
The check covers these 1,536 records before any markup or quotation delimiters are
removed for display.

| Source | File ID | Edition date in header |
| --- | --- | --- |
| Saheeh International | `en.sahih` | 24 Apr 2011 |
| Mohammed Marmaduke William Pickthall | `en.pickthall` | 4 Sep 2010 |
| Muhammad Taqi-ud-Din al-Hilali and Muhammad Muhsin Khan | `en.hilali` | 13 Dec 2010 |
| Muhammad Farooq Khan and Muhammad Ahmed | `hi.farooq` | 18 Mar 2011 |
| Fateh Muhammad Jalandhry | `ur.jalandhry` | 24 Dec 2010 |
| English transliteration | `en.transliteration` | 6 Sep 2010 |

The 66 excerpts were checked against all six sources. For example,
2:286 begins at the first request after two opening statements. In 7:126 the
prayer starts after the speakers address Pharaoh. In 21:87 it starts at the
declaration of Allah’s oneness. Five excerpts finish within a verse.
For these, each edition has its own closing marker. The reader checks
both endpoints and includes all intervening ayahs.

### Limits of the comparison

- A second copy can reproduce a source error. In Urdu 23:97 both copies end
  with **مانگتا ہو**. The next ayah uses **مانگتا ہوں**. The first form
  appears to lack a final **ں**. The app preserves the attributed edition.
- Other editions can differ. The
  [QuranEnc Saheeh snapshot](https://github.com/risan/quran-json/blob/6523a9ad3b73bb7e8cb3a9cdf0ea774b8bab3123/data/quranenc/english_saheeh.json)
  adds an explanatory gloss in 20:25 and uses different wording in 25:74.
  The app keeps the selected Tanzil edition throughout.
- A textual check does not establish a ruling or scholarly endorsement.
  Some selections are invocations by a particular speaker in a particular
  situation. For example, 14:40–41 records Ibrahim’s prayer. See also 9:113–114
  for context on seeking forgiveness for others.

## Repeat the comparison

With Python 3.9+ and the GitHub CLI, run these commands from the repository root.
The snapshots stay outside the app. To verify the list as well, pass the three
plain-text imports named above after `--catalogue` on the first Python command.
The script reads the passage references without executing the files.

```sh
folder=$(mktemp -d)
gh api -H 'Accept: application/vnd.github.raw+json' \
  'repos/risan/quran-json/contents/data/quranpedia/hafs-nastaliq.json?ref=6523a9ad3b73bb7e8cb3a9cdf0ea774b8bab3123' \
  > "$folder/hafs-nastaliq.json"
for name in en.sahih en.pickthall en.hilali en.transliteration hi.farooq ur.jalandhry
do
  gh api -H 'Accept: application/vnd.github.raw+json' \
    "repos/app-furqan/quran_translations/contents/translations/$name.txt?ref=5a5ba89e550a95f1ca94585b90398e5165346bb4" \
    > "$folder/$name.txt"
done
python3 -B tool/verify_dua_sources.py "$folder"
python3 -B tool/test_build_verse_parallels.py
flutter test --no-pub test/duas_test.dart tool/quran_passages_test.dart tool/dua_reader_test.dart
```
