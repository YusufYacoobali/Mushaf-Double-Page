# Quran Dual Page

Quran Dual Page is a Flutter Quran reader for Android and iOS, with single-page
and facing-page Mushaf layouts, recitation audio, translations and reading tools.
The app is live and actively maintained.

## Features

- On first launch, a welcome screen shows how the Mushaf opens in landscape.
  Readers can preview and choose an edition before downloading. New readers
  start at Al-Fatihah with 70% zoom in both orientations. Returning readers
  resume their saved page and keep their zoom and opacity settings.
  If the active edition is damaged, the app first checks for a complete staged
  installation or backup. Readers can also switch to a downloaded copy offline
  or choose to repair the damaged edition. A page that fails to decode offers
  the same recovery options directly in the reader.
- Ten Indo-Pak and Madani editions in **Settings → Pick Mushaf**, with
  filters, recommended editions, zoomable previews and offline availability.
  To free space, open an inactive edition and choose **Remove download**.
  Bookmarks, reading position and recitation audio stay on the device.
- Madani 1441H replaces Classic. Both editions place all 6,236 ayahs on
  files 4–607. Classic readers with a verified 1441H copy and no conflicting
  position resume automatically on matching pages. Others can upgrade now or
  keep reading offline and switch later. Cover and appendix bookmarks stay
  stored separately. If the active edition is damaged and no current edition
  is installed, a verified Classic copy remains available for offline recovery
  at its original position. An inactive Classic download can be removed from the
  bottom of **Pick Mushaf**. Classic is no longer offered for download.
- **Settings → Appearance → Reader glass opacity** previews the controls on
  the current Mushaf. Adjust the tint from 45% to 100% or reset to 65%.
  Increase Contrast has its own setting and also starts at 65% on new installs.
- Single pages in ordinary phone/tablet portrait, facing pages where the layout
  supports them, and display-region handling for foldable devices.
  Facing scans share a height even when marginal symbols make one page wider.
- RTL page-turn animation. Single-page turns use a printed front and blank
  reverse; two-page turns carry the corresponding page content.
- EveryAyah recitation with ranges, surah queues, repeats, background/media
  controls and offline audio saving. Tap selection and printed ayah highlighting
  are available on all ten editions, including ayahs split across pages.
- Automatic page navigation as recitation advances. Scrollable two-page views
  bring the current page's ayah into view; fitted single-page views stay fixed.
- **Study** opens the selected ayah with translations, expandable tafsir and
  surah summaries. Tap the reference to return to the printed verse. Copy or
  share the ayah with its reference and translation credits. Tafsir is available
  separately under **Copy with tafsir**.
- **Read without downloading** opens the bundled text and translations from
  the welcome screen or edition picker. It remembers a separate reading page
  using the 604-page Madani layout.
- **Saved** keeps optional names on page and ayah bookmarks in their edition.
  Choose **New** to keep separate, colour-coded reading positions across
  editions. Each starts at the selected ayah or the first ayah on the page.
  Tap to resume. Long-press or use the menu to rename, recolour, delete or
  explicitly move a position. Turning pages never changes it.
- Reading progress and Quran Journey, reminders and a Tasbeeh counter.
- Offline reading and playback after the required content has been downloaded.

## Study tools

Open **Study → Tools** or **Settings → Study tools**. Selecting an ayah on
the printed page also offers shortcuts for practice and reflections when the
audio controls are idle.

- **Memorisation** lets you choose a passage, recite from memory and uncover a
  word at a time. Mark an ayah **Again** to review it later. The app saves
  your place and keeps a separate review list for each surah.
- **Page turns** uses the closing lines of your downloaded Mushaf as the cue.
  Recite the opening of the next page, reveal it and save difficult turns for
  that edition. You can zoom out to the whole leaf or read the complete ayah
  when it spans both scans.
- **Similar ayahs** highlights differences in wording. Try 7:112 and 26:37,
  or recall what follows two occurrences of the refrain in Ar-Rahman
  (55:13 and 55:16). The app compares words in the bundled Uthmani text,
  ignoring vowel and pause marks for matching and retaining them for display.
  These are textual suggestions. They make no claim about meaning or tafsir.
- **Khatm plan** divides the Quran into reading days using the chosen edition’s
  quarter-juz boundaries. Open the next portion for a temporary end marker,
  then mark a quarter or day as read yourself. You can undo each step. Under
  **Group**, divide the complete Quran among 2–30 readers and copy one or all
  inclusive ayah ranges. Group assignments are generated on demand.
- **Reflections** keeps notes by ayah across editions. The app stores them in
  a separate local database and excludes them from shared ayahs. Device
  backups may include the database.
- **Quranic duas** offers 24 passages by topic. Save favourites, change the
  translation or open the full passage in context.

## Tech stack

- Flutter and Dart.
- Local preferences, files and SQLite content databases.
- Firebase Storage for Mushaf downloads and EveryAyah for recitation recordings.
- A local `quran_pcm_audio` plugin for continuous mobile playback, with the
  vendored `just_audio` backend available as fallback.

## Goal

Provide a simple, accessible reading experience that feels close to reading
from a physical Mushaf, with layouts suited to the current device and window.

## Development and documentation

Run the local checks with Flutter 3.38.1.

```sh
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
python3 -B tool/test_build_verse_parallels.py -v
```

The similarity index stores only references. Rebuild it after updating the
Uthmani source with `python3 tool/build_verse_parallels.py`. The Python checks
verify that the generated asset is reproducible. Increment `_version` in
[BundledDatabase](lib/utils/bundled_database.dart) when replacing any bundled
Arabic text or tafsir database so installed copies are rechecked.

The [edition catalogue](lib/models/mushaf_edition.dart) uses the Firebase
storage path `Quran-images/quran_<id>.zip`. Only previews and page maps ship
with the app. Each map uses the numeric WebP filename, including any offset
for front matter. Switching editions follows the first ayah of the focused page.

To verify the nine additional editions locally, point `MUSHAF_PACKS` at the
directory containing `packs/` and `maps/`. This checks the ZIP digests, uses
the app installer in a temporary directory and compares the previews and
navigation destinations with the source packs.

```sh
flutter test tool/verify_mushaf_packs_test.dart --dart-define=MUSHAF_PACKS=/path/to/Quran-WebP
```

Add `--dart-define=ORIGINAL_MUSHAF_PACKS=/path/to/Qurans` to verify the
two original downloads (`quran_indopak_tajweed.zip` and `madani.zip`) in
the same run. The ten current ZIPs and the retired Classic archive each have
a pinned size and SHA-256 digest.

The maintenance record includes the ordinary-phone rendering commands and the native iOS and Android foldable workflow triggers. [Visual verification on v9](docs/refactoring-backlog.md#visual-verification-on-v9)

- [Audio-following behaviour](docs/audio-vertical-following.md): current
  whole-ayah visibility, single-page policy and page-boundary limitations.
- [Continuous EveryAyah playback](docs/continuous-everyayah-engine.md): audio
  ownership, fallback and native validation commands.
- [iOS playback during UI interaction](docs/ios-pcm-ui-contention.md): native
  thread ownership and verification notes.
- Completed refactors and remaining maintenance opportunities are listed in the [maintenance record](docs/refactoring-backlog.md).

Versioned validation reports, dated investigations and recorded test totals in
`docs/` describe their original delivery. Read their branch/date and validation
scope before treating them as current behaviour or current test results.
