import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  const target = 'madani_1441h_15';
  const page = 'CurrentPage1_$target';
  const origin = 'reading_origin_v1_$target';
  const classicPage = 'CurrentPage1_madani';
  late Map<String, Object> disk;
  String? failKey;
  bool failAfterWriting = false;

  setUpAll(PageAyahIndex.load);
  setUp(() {
    SharedPreferences.resetStatic();
    failKey = null;
    failAfterWriting = false;
    disk = {
      'flutter.mushaf': 'madani',
      'flutter.$classicPage': 102,
      'flutter.$page': 55,
      'flutter.$origin': ['55', 'indopak_tajweed', '77'],
      'flutter.reading_positions_v1': ['kept verbatim'],
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAll') return disk;
      final key = call.arguments['key'] as String;
      final fail = key == 'flutter.$failKey';
      if (fail) failKey = null;
      if (fail && !failAfterWriting) return false;
      if (call.method == 'remove') {
        disk.remove(key);
      } else if (call.method.startsWith('set')) {
        disk[key] = call.arguments['value'];
      } else {
        throw UnsupportedError(call.method);
      }
      if (fail) throw PlatformException(code: 'write_error');
      return true;
    });
  });
  tearDown(() {
    SharedPreferences.resetStatic();
    messenger.setMockMethodCallHandler(channel, null);
  });

  for (final key in [page, origin, 'mushaf']) {
    for (final persisted in [false, true]) {
      test('failed $key preserves both places, persisted=$persisted', () async {
        failKey = key;
        failAfterWriting = persisted;
        final before = Map.of(disk);
        await expectLater(
          StorageManager.selectMushaf(target),
          throwsA(persisted ? isA<PlatformException>() : isA<StateError>()),
        );
        expect(disk, before);
        // Also check the live cache before a restart. Platform string lists
        // come back through the channel as List<Object?>.
        expect(await StorageManager.getMushaf(), 'madani');
        expect(await StorageManager.getCurrentPage(), 102);
        expect(await StorageManager.saved1441Page(), 55);
        expect(
          (await SharedPreferences.getInstance()).getStringList(origin),
          before['flutter.$origin'],
        );
        SharedPreferences.resetStatic();
        expect(await StorageManager.saved1441Page(), 55);
        await StorageManager.selectMushaf(target);
        expect(await StorageManager.getMushaf(), target);
        expect(await StorageManager.getCurrentPage(), 102);
        expect(disk['flutter.$origin'], ['102', 'madani', '102']);
      });
    }
  }

  test('a failed first switch leaves no cached or persisted target', () async {
    disk.remove('flutter.$page');
    disk.remove('flutter.$origin');
    final before = Map.of(disk);
    failKey = 'mushaf';
    await expectLater(StorageManager.selectMushaf(target), throwsStateError);
    expect(disk, before);
    expect(await StorageManager.saved1441Page(), isNull);
    expect(
      (await SharedPreferences.getInstance()).containsKey(origin),
      isFalse,
    );
  });

  test('a rejected legacy page copy does not poison a retry', () async {
    disk.remove('flutter.$classicPage');
    disk['flutter.CurrentPage1'] = 102;
    failKey = classicPage;
    await expectLater(StorageManager.selectMushaf(target), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(classicPage), isFalse);
    expect(await StorageManager.saved1441Page(), 55);
    await StorageManager.selectMushaf(target);
    expect(disk['flutter.$classicPage'], 102);
  });
}
