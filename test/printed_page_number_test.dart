import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/bookmark.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Each bundled preview is the third Quran leaf. These are the WebP file
  // numbers and the numerals visible on the scans, independent of the model.
  const previews = {
    'indopak_tajweed': (6, 6),
    'indopak_classic_11': (12, 4),
    'indopak_classic_13': (3, 4),
    'indopak_classic_15': (4, 4),
    'indopak_classic_16': (5, 4),
    'indopak_tajweed_15': (4, 4),
    'indopak_tajweed_16': (8, 4),
    'madani': (6, 3),
    'madani_1441h_15': (6, 3),
    'madani_tajweed_15': (12, 3),
    'madani_shamarly_15': (6, 3),
  };

  test(
    'saved page labels stay consistent before and after loading ayah maps',
    () async {
      expect(
        previews.keys,
        unorderedEquals(MushafEdition.all.map((e) => e.id)),
      );
      for (final entry in previews.entries) {
        final id = entry.key;
        final (file, printed) = entry.value;
        expect(PageAyahIndex.supportsMushaf(id), isFalse);
        final bookmark = Bookmark(pageNumber: file, mushaf: id);
        expect(bookmark.printedPage, printed, reason: id);
        expect(bookmark.id, '$id:p$file');
        expect(Bookmark.fromMap(bookmark.toMap()).pageNumber, file);
      }
      await PageAyahIndex.load();
      for (final id in [...previews.keys, 'indopak']) {
        final edition = MushafEdition.of(id);
        final (file, printed) = previews[edition.id]!;
        expect(PageAyahIndex.pageOfAyah(1, 1, mushaf: id), file - 2);
        expect(PageAyahIndex.pageOfAyah(2, 1, mushaf: id), file - 1);
        final baqarah = Bookmark(
          pageNumber: file - 1,
          mushaf: id,
          surahNumber: 2,
          ayah: 1,
        );
        expect(baqarah.printedPage, printed - 1, reason: id);
        expect(baqarah.toMap()['pageNumber'], file - 1);
        for (var page = edition.firstPage; page <= edition.lastPage; page++) {
          final number = PageAyahIndex.hasPage(id, page)
              ? printed + page - file
              : page;
          expect(
            PageAyahIndex.printedPage(page, mushaf: id),
            number,
            reason: '$id file $page',
          );
        }
      }
    },
  );
}
