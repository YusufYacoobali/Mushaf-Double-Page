import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  setUp(() {
    SharedPreferences.resetStatic();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAll') {
        return {'flutter.reader_white_background': true};
      }
      if (call.method == 'setBool') {
        if (call.arguments['key'] == 'flutter.dark_mode') {
          throw PlatformException(code: 'unavailable');
        }
        return false;
      }
      throw UnsupportedError(call.method);
    });
  });
  tearDown(() {
    SharedPreferences.resetStatic();
    messenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets(
    'reader controls recover from rejected writes after rotation and reopen',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: Settings()));
      await t.pumpAndSettle();
      for (final label in [
        'Fit text in portrait',
        'Ayah highlighting',
        'Open controls with arrow only',
      ]) {
        final row = find.text(label);
        await t.ensureVisible(row);
        await t.pumpAndSettle();
        await t.tap(row);
        await t.pumpAndSettle();
        expect(
          find.text('Could not save that reader setting.'),
          findsOneWidget,
        );
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
      }
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(const MaterialApp(home: Settings()));
      await t.pumpAndSettle();
      expect(await StorageManager.getAyahHighlightingEnabled(), isTrue);
      expect(await StorageManager.getFitPortraitText(), isTrue);
      expect(await StorageManager.getControlsArrowOnly(), isFalse);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'a rejected preset keeps the last saved colours after reopening',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: Settings()));
      await t.pumpAndSettle();
      final action = find.text('Night');
      await t.ensureVisible(action);
      await t.tap(action);
      await t.pumpAndSettle();
      expect(
        find.text('Could not save all appearance settings.'),
        findsOneWidget,
      );
      expect(await StorageManager.getAppDarkMode(), isFalse);
      expect(await StorageManager.getDarkMode(), isFalse);
      expect(await StorageManager.getReaderWhiteBackground(), isTrue);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(const MaterialApp(home: Settings()));
      await t.pumpAndSettle();
      expect(AppPalette.of(t.element(find.text('Dark Mode'))).isDark, isFalse);
      expect(t.takeException(), isNull);
    },
  );
}
