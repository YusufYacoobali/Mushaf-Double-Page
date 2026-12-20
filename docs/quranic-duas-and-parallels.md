# Checking Quranic duas and Similar ayahs

## Dua selection

The 24 selections span 40 ayahs. The review used both bundled Arabic databases
(`assets/arabic-text/uthmani.db` and `indopak.db`) with the surrounding passage
in Saheeh International (`assets/translations/en.sahih.txt`). The table records
who is praying or what is being asked. Its descriptions are editorial notes.
This source check carries no independent scholarly endorsement.

Six selections use whole ayahs. For the other 18, **Dua excerpt** begins at
the numbered word of the first ayah, counting from one and skipping standalone
signs. It runs through the end of the last ayah. No words are spliced together.
Marks are retained even where they reflect recitation joined to the preceding
word. **Dua excerpt** also shows the corresponding part of the selected
translation or transliteration. A unique opening in each named source locates
the prayer within its first ayah. The remaining ayahs are included in full.
No translated wording is generated. If the expected opening is missing or
ambiguous, the reader can still use **Full ayah** to see the complete passage
and its translation, including any narrative. **Read in context** opens the
passage in the reader. See [Dua source checks](dua-sources.md) for the
cross-checks and limitations.

| Passage | Start | Context checked |
| --- | --- | --- |
| 1:5–7 | Whole | Address to Allah asking for help and guidance. References count the Bismillah as 1:1. |
| 3:8 | Whole | Prayer for steadfast hearts and mercy following 3:7. |
| 18:10 | 7 | The companions of the cave ask for mercy and right guidance. |
| 20:114 | 15 | The request for knowledge after the instruction to say it. |
| 20:25–28 | 2 | Musa asks for ease and clear speech before going to Pharaoh. |
| 2:286 | 13 | Requests for forbearance, forgiveness, mercy and help after the opening statements. |
| 28:24 | 8 | Musa addresses his Lord in need after watering the flock. |
| 7:126 | 11 | The believers threatened by Pharaoh ask for patience and to die in submission. |
| 17:24 | 8 | The request for mercy for parents after the instruction. |
| 25:74 | 3 | The servants of the Most Merciful ask for comfort in their families and to lead the righteous. |
| 3:38 | 6 | Zakariyya asks for good offspring. |
| 14:40–41 | Whole | Ibrahim asks to establish prayer and for forgiveness for himself, his parents and the believers. |
| 7:23 | 2 | Adam and his wife acknowledge wrongdoing and seek forgiveness and mercy. |
| 21:87 | 15 | Yunus glorifies Allah and acknowledges wrongdoing. The response to this invocation follows in 21:88. |
| 23:118 | 2 | The appeal for forgiveness and mercy after the instruction to say it. |
| 59:10 | 6 | Later believers seek forgiveness and freedom from resentment. |
| 113:1–5 | Whole | Complete surah seeking refuge, including the opening command. |
| 114:1–6 | Whole | Complete surah seeking refuge from whispering, including the opening command. |
| 23:97–98 | 2 | Both parts of the request for refuge from devils. |
| 28:21 | 6 | Musa seeks safety from wrongdoing people as he leaves the city. |
| 2:201 | 4 | Request for good in both worlds and protection from the Fire, distinct from 2:200. |
| 27:19 | 6 | Sulayman asks for gratitude, good deeds and admission among righteous servants. |
| 2:127 | 8 | Ibrahim and Ismail ask for acceptance. The next ayah introduces dual forms specific to the two speakers. |
| 26:83 | Whole | Ibrahim asks for judgment and to join the righteous. |

The selection avoids detaching the dependent clause about Ayyub in 21:83
and generalising the reference to Pharaoh in 66:11. Their replacements
28:21 and 26:83 use their own reference IDs for favourites.

## Similar ayahs

The shipped index contains only references. The reader lists all qualifying
matches on one page. Each pair can be opened from either side, and each
ayah's list is ranked by shared wording. The criteria are selective and
make no claim of equivalent meaning. The index covers 1,733 source ayahs
and 4,398 directed suggestions (2,199 distinct pairs). Of these, 1,370
directed suggestions require matching normalised words and two different
next ayahs within the respective surahs. Five pairs have different raw text despite
matching words. The only differences are pause signs (2:162 and 3:88,
11:110 and 41:45, 16:55 and 30:34) or a shadda on the opening mim when
read in connection (15:5 and 23:43, 79:33 and 80:32). A separate check
compares the fully vocalised strings for this reason.

Matching ignores vowel marks, pause signs and tatweel. It treats alif wasla
as alif and preserves the combining hamza as a hamza. Highlighting uses a
longest common subsequence of these words. The displayed text always uses
the original Uthmani characters. Multiple equally short alignments are possible.
A word in the selected ayah is highlighted if it differs in any comparison.
Each listed ayah is compared only with the selected ayah. See the
[Arabic text and matching checks](similar-ayah-sources.md) for details.

Regression examples include the reordered phrases of 2:58 and 7:161, the
pronoun order in 6:151 and 17:31, the spellings in 14:34 and 16:18, and the
openings of 39:71 and 39:73. A short common formula alone, as in 16:76
and 66:11, is insufficient.

## Reproduce the checks

Run from the repository root with Flutter, Python 3 and the bundled assets.

```sh
python3 -B tool/test_build_verse_parallels.py
flutter test --no-pub --concurrency=2 test/duas_test.dart test/verse_parallels_test.dart tool/quran_passages_test.dart
```

The Python tests regenerate the index in memory and compare it to the shipped
file. The Dart audit checks every selection against independently recorded
boundaries, including a checksum of the source passages in both scripts.
It compares Python and Dart tokens for all 6,236 Uthmani ayahs, validates
each continuation, rejoins every pair of displayed texts and checks the
highlight count with a separate edit-distance algorithm. The widget tests
also check source availability and navigation.

After intentional matching changes, run `python3 -B tool/build_verse_parallels.py`
to regenerate the index. If the passage checksum changes, review the affected
Arabic and context before updating the fixture in `tool/read_quran_passages.py`.
