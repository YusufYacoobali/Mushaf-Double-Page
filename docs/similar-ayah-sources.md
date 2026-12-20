# Similar ayahs source check

The app reads the full Arabic from `assets/arabic-text/uthmani.db`. The
[comparison index](../assets/arabic-text/verse_parallels.json) contains only
verse references. [The generator](../tool/build_verse_parallels.py) selects
and ranks them by shared wording for memorisation practice. A link implies
no equivalence of meaning, commentary or scholarly endorsement.

## Text verification

All 6,236 references across 114 surahs matched the vocalised text in a
[pinned copy of Tanzil Uthmani](https://github.com/risan/quran-json/blob/6523a9ad3b73bb7e8cb3a9cdf0ea774b8bab3123/data/tanzil/uthmani.json).
The [snapshot manifest](https://github.com/risan/quran-json/blob/6523a9ad3b73bb7e8cb3a9cdf0ea774b8bab3123/data/meta/sources.json)
identifies the [Tanzil Project](https://tanzil.net/) as the source of the
reference text and records its checksum. This comparison checks the text
already in the app. The original supplier of the app's database is unconfirmed.

The verification keeps letters, vowels, shadda, word boundaries and signs
attached to words. It ignores tatweel, extra whitespace and standalone pause,
section and prostration signs. It also accounts for the unnumbered basmala
prefixed by this snapshot to 112 opening ayahs. The test verifies each prefix
before comparing the numbered ayah. It keeps 1:1 in full and leaves 9:1
unchanged. These steps affect only the verification. The app continues to
display the original characters from its database.

## Match verification

The generator now retains every qualifying pair in both directions. Its
thresholds still exclude isolated words and many common formulas. Among the
2,199 distinct pairs from 1,733 ayahs, independent checks found the following.

| Pairs | Evidence after word normalisation |
| ---: | --- |
| 685 | Same wording, followed by distinct ayahs within the respective surahs |
| 1,503 | Different wording with a shared run of at least three consecutive words |
| 11 | Four words on each side, with exactly one changed word |

The index has 4,398 directed links. For example, 55:13 links to all 30
other occurrences of its refrain. A long ayah may share just its opening or
one phrase with another. The [boundary and wording notes](quranic-duas-and-parallels.md)
describe the five repeated pairs that differ in pause signs or a joining
shadda. A separate test checks the fully vocalised text of those pairs.

## Reproduce

Run `python3 -B tool/test_build_verse_parallels.py` from the repository root
to rebuild the index in memory, verify reverse links and run the offline
checksum comparison. For a fresh reference-by-reference comparison, the
following commands download the pinned public snapshot outside the project.
The test verifies the file's SHA-256 against the manifest before reading it.

```sh
snapshot=$(mktemp)
gh api -H 'Accept: application/vnd.github.raw+json' \
  'repos/risan/quran-json/contents/data/tanzil/uthmani.json?ref=6523a9ad3b73bb7e8cb3a9cdf0ea774b8bab3123' \
  > "$snapshot"
TANZIL_UTHMANI_JSON="$snapshot" python3 -B tool/test_build_verse_parallels.py
```

If the checksum changes, compare each affected reference against the
published text and check the print conventions before replacing the fixture.
