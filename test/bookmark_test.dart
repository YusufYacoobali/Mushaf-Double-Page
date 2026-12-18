import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/bookmark.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'broken records do not block loading, saving or removing valid bookmarks',
    () async {
      SharedPreferences.setMockInitialValues({
        'bookmarks1': [
          '{"pageNumber":43}',
          '{',
          'null',
          '[]',
          '{"pageNumber":"45"}',
          '{"pageNumber":-1}',
          '{"pageNumber":852}',
          '{"pageNumber":14,"ayah":2}',
          '{"pageNumber":12,"surahNumber":115,"ayah":1}',
          '{"pageNumber":4,"surahNumber":1,"ayah":8}',
          '{"pageNumber":4,"surahNumber":"1","ayah":1}',
          '{"pageNumber":4,"surahNumber":1,"ayah":1,"mushaf":"indopak"}',
          '{"mushaf":"madani","pageNumber":5}',
          '{"mushaf":"madani"}',
        ],
      });
      const id = 'indopak_tajweed';
      final saved = await StorageManager.getBookmarks(id);
      expect(saved.map((b) => b.pageNumber), [43, 4]);
      expect(saved.last.isAyah, isTrue);
      saved.removeAt(0);
      saved.add(Bookmark(pageNumber: 32, mushaf: id));
      await StorageManager.saveBookmarks(saved, mushaf: id);
      expect((await StorageManager.getBookmarks(id)).map((b) => b.pageNumber), [
        4,
        32,
      ]);
      await StorageManager.saveBookmarks([], mushaf: id);
      expect(await StorageManager.getBookmarks(id), isEmpty);
      expect(
        (await StorageManager.getBookmarks('madani')).single.pageNumber,
        5,
      );
    },
  );

  test('an invalid bookmark container does not stop new saves', () async {
    SharedPreferences.setMockInitialValues({'bookmarks1': 'invalid'});
    expect(await StorageManager.getBookmarks('madani'), isEmpty);
    await StorageManager.saveBookmarks([
      Bookmark(pageNumber: 14, mushaf: 'madani'),
    ]);
    expect((await StorageManager.getBookmarks('madani')).single.pageNumber, 14);
  });
  test('page bookmark round-trips and is identified by page', () {
    final b = Bookmark(pageNumber: 70, mushaf: 'indopak_tajweed');
    expect(b.isAyah, false);

    final restored = Bookmark.fromMap(b.toMap());
    expect(restored.pageNumber, 70);
    expect(restored.isAyah, false);
    expect(restored.surah, isNotNull);

    expect(b.sameAs(Bookmark(pageNumber: 70, mushaf: 'indopak_tajweed')), true);
    expect(
      b.sameAs(Bookmark(pageNumber: 71, mushaf: 'indopak_tajweed')),
      false,
    );
  });

  test('ayah bookmark round-trips and is identified by surah:ayah', () {
    final b = Bookmark(
      pageNumber: 42,
      mushaf: 'indopak_tajweed',
      surahNumber: 2,
      ayah: 255,
    );
    expect(b.isAyah, true);
    expect(b.surah, 'Al-Baqarah');

    final restored = Bookmark.fromMap(b.toMap());
    expect(restored.isAyah, true);
    expect(restored.surahNumber, 2);
    expect(restored.ayah, 255);
    expect(restored.pageNumber, 42);

    // Identity ignores the page for ayah bookmarks.
    expect(
      b.sameAs(
        Bookmark(
          pageNumber: 999,
          mushaf: 'indopak_tajweed',
          surahNumber: 2,
          ayah: 255,
        ),
      ),
      true,
    );
    expect(
      b.sameAs(
        Bookmark(
          pageNumber: 42,
          mushaf: 'indopak_tajweed',
          surahNumber: 2,
          ayah: 256,
        ),
      ),
      false,
    );
    // An ayah bookmark never matches a page bookmark.
    expect(
      b.sameAs(Bookmark(pageNumber: 42, mushaf: 'indopak_tajweed')),
      false,
    );
  });
}
