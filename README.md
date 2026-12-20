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
- **Study** opens translations, tafsir and surah summaries.
- **Study tools → Memorisation** uses one selection of surahs and Juz for
  ayah recall, page turns or a mixed quiz. The app remembers the quiz mode,
  number of questions, number of ayahs to continue and Look or Listen choice.
  Page turns always use the printed Mushaf. After revealing an answer, use
  **Read in context** to explore nearby pages and return to the same question
  without moving your reading position. Retry missed questions at the end.
- The bottom of **Settings** shows the iOS release version and build number
  on both iOS and Android.
- **Bookmarks** keeps optional names on page and ayah bookmarks in their edition.
  Choose **New** to keep separate, colour-coded reading positions across
  editions. Each starts at the selected ayah or the first ayah on the page.
  Tap to resume. Long-press or use the menu to rename, recolour or move a
  position. Turning pages never changes it. The bin removes a bookmark or
  position immediately. Tap **Undo** to restore the most recent deletion.
- Reading progress and Quran Journey, reminders and a Tasbeeh counter.
- Offline reading and playback after the required content has been downloaded.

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
```

The [edition catalogue](lib/models/mushaf_edition.dart) uses the Firebase
storage path `Quran-images/quran_<id>.zip`. Only previews and page maps ship
with the app. Each map uses the numeric WebP filename, including any offset
for front matter. Switching editions follows the first ayah of the focused page.

The welcome animation bundles the first spread of the King Fahd Complex's
[green Madani 1441H edition](https://archive.org/details/MushafMadinaHafsGreen1441).
The [source PDF and checksum](https://github.com/ahmadbadr80/Rafiq-Content/releases/tag/mushaf-madinah-1441-v1)
identify the 640-page scan. PDF pages 4 and 5 show Al-Fatihah on the right
and the start of Al-Baqarah on the left. Both PNGs are 48 dpi Poppler renders
with only the blank side margins trimmed to fit the animated book.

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
