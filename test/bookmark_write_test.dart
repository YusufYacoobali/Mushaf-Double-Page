import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/reading_position.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reading_position_test.dart' show indo, openSheet, tap;

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  setUpAll(PageAyahIndex.load);
  setUp(() {
    SharedPreferences.resetStatic();
    final values = <String, Object>{
      'flutter.bookmarks1': <String>['{"pageNumber":6,"name":"Old"}'],
    };
    var first = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAll') return values;
      if (call.method == 'setStringList') {
        if (first) {
          first = false;
          if (call.arguments['key'] == 'flutter.reading_positions_v1') {
            throw PlatformException(code: 'unavailable');
          }
          return false;
        }
        values[call.arguments['key']] = call.arguments['value'];
        return true;
      }
      throw UnsupportedError(call.method);
    });
  });
  tearDown(() {
    SharedPreferences.resetStatic();
    messenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets(
    'failed bookmark rename retains draft through rotation and retry',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await openSheet(t);
      await tap(t, find.byTooltip('Edit Old'));
      await t.enterText(find.byType(TextField), 'Friday');
      await tap(t, find.text('Save changes'));
      expect(find.text('Could not save. Please try again.'), findsOneWidget);
      expect((await StorageManager.getBookmarks(indo)).single.name, 'Old');
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Friday',
      );
      await tap(t, find.text('Save changes'));
      expect(find.byType(TextField), findsNothing);
      expect((await StorageManager.getBookmarks(indo)).single.name, 'Friday');
    },
  );

  testWidgets('failed position write retains chosen colour until retry', (
    t,
  ) async {
    await openSheet(t);
    await tap(t, find.text('New'));
    await tap(t, find.text('Hifdh'));
    await tap(t, find.byTooltip('Gold'));
    await tap(t, find.text('Save position'));
    expect(find.text('Could not save. Please try again.'), findsOneWidget);
    expect(await StorageManager.getReadingPositions(), isEmpty);
    await tap(t, find.text('Save position'));
    final position = (await StorageManager.getReadingPositions()).single;
    expect(position.name, 'Hifdh');
    expect(position.colour, PositionColour.gold);
    expect(position.origin.id, '$indo:2:5');
  });
}
