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
  To find a familiar printed copy, open **Match my Mushaf** and choose its
  script, line count and use of colour for tajweed. Leave uncertain choices
  on **Any**. When no copy matches, the closest results explain what differs.
  Back from a preview restores your filters. Use **Compare editions** to
  inspect two page styles together.
  Zooming either preview adjusts both without changing the installed Mushaf.
  To free space, open an inactive edition and choose **Remove download**.
  Bookmarks, reading position and recitation audio stay on the device.
- Madani 1441H replaces Classic. Both editions place all 6,236 ayahs on
  files 4–607. Classic readers with a verified 1441H copy and no conflicting
  position resume automatically on matching pages unless they chose to keep
  reading Classic offline. You can switch later from **Pick Mushaf**. If
  both copies have a saved position, choose which to resume. Cover and
  appendix bookmarks stay separate. If the active edition is damaged and
  no current edition is installed, a verified Classic copy remains available
  for offline recovery at its original position. You can remove an inactive
  Classic download from the bottom of **Pick Mushaf**. Classic is no longer
  offered for download.
- **Settings → Appearance** offers Day and Night presets. Reader glass opacity previews the controls on
  the current Mushaf. Adjust the tint from 45% to 100% or reset to 65%.
  Increase Contrast has its own setting and also starts at 65% on new installs.
- Single pages in ordinary phone/tablet portrait, facing pages where the layout
  supports them, and display-region handling for foldable devices.
  Facing scans share a height even when marginal symbols make one page wider.
  With the controls open, an available portrait margin shows the printed page,
  verse range and current quarter of the juz. Tap the page number to jump.
  Tap the × beside a selected reference to clear it. **Quran → Go to ayah or page**
  accepts Western, Arabic and Persian digits, including pasted references
  such as `٢:٢٥٥`. Choose **Page → Page in another edition** when someone
  gives you a page number from a different Mushaf. It matches whole ayahs
  and offers each leaf containing them. Line breaks can differ. Expand a
  juz to see its four starting references in the current edition.
- RTL page-turn animation. Single-page turns use a printed front and blank
  reverse; two-page turns carry the corresponding page content.
- EveryAyah recitation with ranges, surah queues, repeats, background/media
  controls and offline audio saving. Tap selection and printed ayah highlighting
  are available on all ten editions, including ayahs split across pages.
  Choose **Audio → Saved → Save current setup** to reuse a passage or a queue
  with the same reciter and repeat pattern. Loading a saved setup leaves
  playback alone until you press Play. New profiles play once by default.
  Previously saved repeat choices still apply. If a recording fails, you can
  retry it or choose another reciter and press **Play selection**.
- **Audio → Listen & recall** plays one ayah once or three times, then waits
  while you recite. Reveal the Arabic to check yourself. Mark difficult ayahs
  for another round in this session. The app never records or grades your voice.
- Automatic page navigation as recitation advances. Scrollable two-page views
  bring the current page's ayah into view; fitted single-page views stay fixed.
- **Study** opens the selected ayah with translations, expandable tafsir and
  surah summaries. Tap the reference to return to the printed verse. Copy or
  share the ayah with its reference and translation credits. Tafsir is available
  separately under **Copy with tafsir**. Tap the page number to jump directly.
  If you scroll to another ayah, **Tools** opens at the verse in view.
- **Read without downloading** opens the bundled text and translations from
  the welcome screen or edition picker. It remembers a separate place using
  the 604-page Madani layout. Tap a verse pin or choose **Resume from here**
  in the ayah menu to resume at a particular ayah on that page. Moving to
  another page updates this reading position. Tap the surah name and choose
  **Go to** for a specific ayah or printed page. Changing the font or
  translation keeps the verse in view and leaves your pin in place.
- **Saved** keeps optional names on page and ayah bookmarks in their edition.
  Choose **New** to keep separate, colour-coded reading positions across
  editions. Each starts at the selected ayah or the first ayah on the page.
  Tap to resume. Long-press or use the menu to rename, recolour, delete or
  explicitly move a position. Turning pages never changes it. View bookmarks
  in page order, newest first or by name.
- **Your Quran Journey** displays activity by month alongside reading and
  listening totals. Under **What I read**, record a dated ayah range, including
  passages read on paper. Choose each end from the surah list and numbered
  ayah grid. The log keeps repeated readings, counts distinct
  ayahs separately and lets you resume after your latest passage. The app
  only adds passages you enter. You can edit or remove them on this device.
- Tasbeeh keeps separate counts for each dhikr and preserves the count when
  you rename a custom entry.
- Offline reading and playback after the required content has been downloaded.

## Study tools

Open **Study → Tools** or **Settings → Study tools**. Selecting an ayah on
the printed page also offers shortcuts for practice and reflections when the
audio controls are idle.

- **Mushaf & meaning** follows your printed page and highlights the ayah you
  tap. In landscape, the meaning appears beside the page. Use the eye button
  to recall the meaning before revealing it. Switch to Arabic text for a
  reflowable view, or use the page links to follow a long ayah across leaves.
  The open-book button returns to the selected leaf. Back keeps your old
  position. Tap the source name to compare two translations for this session
  or swap their order. Arabic text and meaning scroll independently.
  You can also enter from **Translate ayah** in the reader.
- **Follow a lesson** works with a downloaded copy or in the text reader.
  Choose **Go to** for the teacher’s reference. After a page jump the next
  jump starts in the same source edition. Tap **Keep** to collect ayahs in
  teaching order. Open **List** to revisit one, remove it, copy the numbered
  references or clear the list. **Undo** returns a removed ayah to its
  original slot. Kept references stay on this device between sessions.
  Back leaves your personal reading place alone. Use the book button when
  you want to move there.
- **Memorisation** lets you choose a passage, recite from memory and uncover a
  word at a time. Mark an ayah **Again** to review it later. The app saves
  your place and keeps a separate review list for each surah. Ask for the
  previous ayah as a cue or continue with the next passage after a round.
  **Continue from a cue** tests the joins between ayahs. Use the surrounding
  context to distinguish a repeated cue, then retry the joins you missed.
- **Page turns** uses the closing lines of your downloaded Mushaf as the cue.
  Recite the opening of the next page, reveal it and save difficult turns for
  that edition. Jump by printed page number, revisit just your saved turns,
  zoom out to the whole leaf or read a complete ayah that crosses pages.
- **Similar ayahs** highlights differences in wording. Try 7:112 and 26:37,
  or recall what follows two occurrences of the refrain in Ar-Rahman
  (55:13 and 55:16). The app compares words in the bundled Uthmani text,
  ignoring vowel and pause marks for matching and retaining them for display.
  Cover both ayahs to practise the difference, then reveal their openings
  or the first words after a repeated refrain. These are textual suggestions.
  They make no claim about meaning or tafsir.
- **Khatm plan** divides the Quran into reading days using the chosen edition’s
  quarter-juz boundaries. Open the next portion for a temporary end marker,
  then mark a quarter or day as read yourself. If you stop partway through,
  choose **Mark read through** on your last ayah and check the range before
  confirming. You can undo each step. Under **Group**, divide the complete
  Quran among 2–30 readers and copy one or all inclusive ayah ranges. Pin
  your own assignment, tick a reading when that reader confirms it, undo
  mistakes and use **Copy remaining** to follow up. The first copy or
  confirmation locks the division so that further changes to the group
  size require **New group reading**. Only the organiser’s
  device keeps the numbered assignments and checkmarks. Nothing is sent
  automatically.
- **Reflections** keeps notes by ayah across editions. The app stores them in
  a separate local database and excludes them from shared ayahs. Device
  backups may include the database. In landscape you can read the ayah and
  translation beside the note while editing. When you return to a filtered
  journal, your search is still there.
- **Quranic duas** offers 24 passages by topic. Save favourites, change the
  translation, show Arabic alone or open the full passage in context. Move directly between
  duas in the current topic or your favourites.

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

See the [portrait and landscape checks](docs/reader-orientation.md) for
reader workflows, edition boundaries and recovery scenarios.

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
