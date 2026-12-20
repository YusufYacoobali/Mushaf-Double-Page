import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/utils/reader_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/rejected_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pageKey = 'CurrentPage1_indopak_tajweed';
  const originKey = 'reading_origin_v1_indopak_tajweed';
  const origin = ['21', 'madani_1441h_15', '15'];

  for (final cached in [false, true]) {
    test(
      'a rejected page save preserves the last location (cached=$cached)',
      () async {
        final store = RejectingPreferences({
          pageKey: 21,
          originKey: origin,
        }, cacheRejected: cached)..install();
        store.rejected.add(pageKey);
        await expectLater(StorageManager.saveCurrentPage(25), throwsStateError);
        final prefs = await SharedPreferences.getInstance();
        expect(await StorageManager.getCurrentPage(), 21);
        expect(prefs.getStringList(originKey), origin);
        await prefs.reload();
        expect(await StorageManager.getCurrentPage(), 21);
        store.rejected.clear();
        await StorageManager.saveCurrentPage(26);
        await prefs.reload();
        expect(await StorageManager.getCurrentPage(), 26);
        expect(prefs.containsKey(originKey), isFalse);
      },
    );
  }

  test(
    'leaving Settings immediately ignores a rejected Dark Mode change',
    () async {
      final store = RejectingPreferences({}, cacheRejected: true)..install();
      store.rejected.add('app_dark_mode');
      await SharedPreferences.getInstance();
      final saved = expectLater(
        StorageManager.saveAppDarkMode(true),
        throwsStateError,
      );
      expect(await StorageManager.getAppDarkMode(), isFalse);
      await saved;
    },
  );

  test('rapid failed page saves retain the last successful page', () async {
    final store = RejectingPreferences({pageKey: 21}, cacheRejected: true)
      ..install();
    store.rejected.add(pageKey);
    await Future.wait([
      for (final page in [22, 23, 24])
        expectLater(StorageManager.saveCurrentPage(page), throwsStateError),
    ]);
    expect(await StorageManager.getCurrentPage(), 21);
  });

  test(
    'failed reader settings restore both the old value and missing defaults',
    () async {
      final store = RejectingPreferences({
        'dark_mode': true,
        'quran_single_page_scale': .8,
      }, cacheRejected: true)..install();
      store.rejected.addAll([
        'dark_mode',
        'app_dark_mode',
        'ayah_highlighting_enabled',
        'reader_fit_portrait_text',
        'reader_controls_arrow_only',
        'reader_white_background',
        'quran_single_page_scale',
        'quran_landscape_page_scale',
      ]);
      for (final save in [
        () => StorageManager.saveDarkMode(false),
        () => StorageManager.saveAppDarkMode(true),
        () => StorageManager.saveAyahHighlightingEnabled(false),
        () => StorageManager.saveFitPortraitText(false),
        () => StorageManager.saveControlsArrowOnly(true),
        () => StorageManager.saveReaderWhiteBackground(true),
        () => StorageManager.savePageScalePortrait(.95),
        () => StorageManager.savePageScaleLandscape(.90),
      ]) {
        await expectLater(save(), throwsStateError);
      }
      expect(await StorageManager.getDarkMode(), isTrue);
      expect(await StorageManager.getAppDarkMode(), isFalse);
      expect(await StorageManager.getAyahHighlightingEnabled(), isTrue);
      expect(await StorageManager.getFitPortraitText(), isTrue);
      expect(await StorageManager.getControlsArrowOnly(), isFalse);
      expect(await StorageManager.getReaderWhiteBackground(), isFalse);
      expect(await StorageManager.getPageScalePortrait(), .8);
      expect(await StorageManager.getPageScaleLandscape(), .7);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(prefs.getKeys(), {'dark_mode', 'quran_single_page_scale'});
    },
  );

  test('failed opacity write restores the live preview', () async {
    final store = RejectingPreferences({
      ReaderGlass.key: .8,
    }, cacheRejected: true)..install();
    store.rejected.add(ReaderGlass.key);
    await ReaderGlass.load();
    await expectLater(ReaderGlass.setOpacity(.95), throwsStateError);
    expect(ReaderGlass.opacity.value, .8);
    await ReaderGlass.load();
    expect(ReaderGlass.opacity.value, .8);
  });
}
