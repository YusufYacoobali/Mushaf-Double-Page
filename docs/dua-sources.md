# Quranic dua source checks

The [passage list](quranic-duas-and-parallels.md#dua-selection) records the
speaker, context and first word for all 24 selections. Six use complete ayahs.
The remaining 18 start within an ayah. Each excerpt is a continuous quotation.
The topic headings and titles are navigation aids.

## Arabic

The app displays text from the reader’s own Arabic databases. All 40 referenced
ayahs matched the following public snapshots after the comparisons described
below. These are independent copies for verification. The app does not download
them or display text modified by the comparison.

- **Uthmani** uses the same [Tanzil check](similar-ayah-sources.md) as Similar
  ayahs. It covers all 6,236 ayahs, including both complete refuge surahs.
- **Indo-Pak** was compared with the
  [Quranpedia Hafs Nastaliq snapshot](https://github.com/risan/quran-json/blob/6523a9ad3b73bb7e8cb3a9cdf0ea774b8bab3123/data/quranpedia/hafs-nastaliq.json).
  The check preserves vowels and hamzas. It accounts for printed verse
  markers, pause signs, joining controls, spacing and different encodings of
  madd, the small mim and the hamza in 28:21. The Al-Fatiha reference numbers
  count the Bismillah as 1:1 even when the printed numbers differ.

## Translations and transliteration

The file headers credit [Tanzil](https://tanzil.net/trans/). The 40 complete
source records in each of the six bundled files exactly matched the corresponding
rows in a [fixed copy of those editions](https://github.com/app-furqan/quran_translations/tree/5a5ba89e550a95f1ca94585b90398e5165346bb4/translations).
The check covers these 240 records before any markup or quotation delimiters are
removed for display.

| Source | File ID | Edition date in header |
| --- | --- | --- |
| Saheeh International | `en.sahih` | 24 Apr 2011 |
| Mohammed Marmaduke William Pickthall | `en.pickthall` | 4 Sep 2010 |
| Muhammad Taqi-ud-Din al-Hilali and Muhammad Muhsin Khan | `en.hilali` | 13 Dec 2010 |
| Muhammad Farooq Khan and Muhammad Ahmed | `hi.farooq` | 18 Mar 2011 |
| Fateh Muhammad Jalandhry | `ur.jalandhry` | 24 Dec 2010 |
| English transliteration | `en.transliteration` | 6 Sep 2010 |

Each of the 108 excerpt openings was checked in its own source. For example,
2:286 begins at the first request after two opening statements. In 7:126 the
prayer starts after the speakers address Pharaoh. In 21:87 it starts at the
declaration of Allah’s oneness. The app keeps the rest of the selected passage,
including all the continuation ayahs of 20:25–28 and 23:97–98.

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
The snapshots stay outside the app.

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
flutter test --no-pub test/duas_test.dart tool/quran_passages_test.dart
```
