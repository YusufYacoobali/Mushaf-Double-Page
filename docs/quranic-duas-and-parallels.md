# Checking Quranic duas and Similar ayahs

## Dua selection

The catalogue has 139 distinct ranges across 256 ayahs. The 101 topic
cards in the October 2026 Quran.com collection can each point to several
passages and can share passages. The app lists each range once, grouped under
nine local headings. Titles describe the reading. Some passages are stories,
praise, instructions or reflections. They are included in context and carry
no claim of a particular devotional benefit or scholarly endorsement.

The [review table](../tool/dua_passages.csv) covers all 139 ranges. Its
first three columns describe **Full ayah** or **Full ayahs**. The remaining
columns specify the first and last ayahs and words for **Dua excerpt**.
Positions start at one and skip standalone signs. An empty last word means
to read to the end of that ayah. All intermediate ayahs stay intact.

There are 66 excerpts and 73 readings shown in full. The reader quotes the
original Arabic continuously in either script. Translation markers locate
the corresponding text separately in each edition. If a marker is missing or
ambiguous the complete translation remains available in the full view.
**Read in context** opens the first ayah of the visible selection.

### Original selections

The original 24 readings keep their existing favourite IDs. Four now open
as the shorter selection inside a wider passage. The full ranges for 1:5–7,
3:8, 2:127 and 26:83 are 1:1–7, 3:8–9, 2:127–128 and 26:78–85 respectively.
2:127–129 also has its own entry including the prayer for a messenger.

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

### Additional context checks

- 2:126, 7:43, 7:156 and 28:16 end the excerpt before a response or
  change of speaker. In 21:112 the excerpt stops after the request for judgement.
- 21:83 and 54:10 keep the introductory wording with the dependent clause.
  21:83–84 separately includes the answer. 38:41 stays whole within 38:41–44.
- 66:11 identifies the speaker as Pharaoh’s wife. 23:28–29 opens at the
  request for a blessed landing in 23:29. 3:52–53 opens at the prayer of
  the disciples in 3:53.
- The separate readings 2:285 and 2:285–286, 21:83 and 21:83–84, 21:85 and
  21:85–86 each have independent favourites. The same applies to the two
  ranges starting at 2:127.

See [Dua source checks](dua-sources.md) for the comparisons and limitations.

## Similar ayahs

The shipped index contains only references. The reader lists all qualifying
matches on one page. The selected ayah and its matches appear in ascending
surah and ayah order. The selected ayah keeps its place in the list and
remains the basis for highlighting. Each card shows its own full Uthmani
text until the reader chooses recall mode. Each pair can be opened from
either side. The criteria are selective and make no claim of equivalent
meaning. The index covers 1,733 source ayahs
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
each continuation, checks the order and full text of all 6,131 cards across
the 1,733 comparison lists, and verifies the highlight count with a separate
edit-distance algorithm. The widget tests also check source availability
and navigation.

After intentional matching changes, run `python3 -B tool/build_verse_parallels.py`
to regenerate the index. If the passage checksum changes, review the affected
Arabic and context before updating the fixture in `tool/read_quran_passages.py`.
