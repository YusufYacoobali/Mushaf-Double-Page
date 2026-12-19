import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'package:mushaf_two_page/components/translation/translation_ayah_row.dart';
import 'package:mushaf_two_page/components/translation/translation_content.dart';
import 'package:mushaf_two_page/practice/practice_page.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/tafseer_manager.dart';
import 'package:mushaf_two_page/utils/translation_preferences.dart';

const _translation = 'Fateh Jalandhry (Urdu)';
const _tafseer = 'Tafseer Ibn Kathir (Urdu)';
const _urdu = 'یہ ایک مثال ہے، یہاں ایک اور ہے۔';
const _item = TranslationAyah(
  surah: 2,
  ayah: 255,
  arabic: 'Arabic fixture',
  translations: {
    _translation: _urdu,
    'Muhammad M. Pickthall': 'English fixture',
  },
  tafseers: {_tafseer: 'اردو'},
);

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  test(
    'cites each translation separately and only includes commentary by request',
    () {
      const expected =
          'Quran 2:255 · Al-Baqarah\n\nArabic fixture\n\n$_urdu\n— $_translation\n\nEnglish fixture\n— Muhammad M. Pickthall';
      expect(_item.citation(includeArabic: true), expected);
      expect(
        _item.citation(includeArabic: false),
        isNot(contains('Arabic fixture')),
      );
      expect(
        _item.citation(includeArabic: true, includeTafsir: true),
        '$expected\n\nTafsir · $_tafseer\nاردو',
      );
    },
  );

  test(
    'the Urdu loader preserves punctuation and paragraph boundaries',
    () async {
      databaseFactory = databaseFactorySqflitePlugin;
      final directory = await Directory.systemTemp.createTemp('study-urdu');
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const sqlite = MethodChannel('com.tekartik.sqflite');
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(sqlite, null);
        await directory.delete(recursive: true);
      });
      messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
      messenger.setMockMethodCallHandler(sqlite, (call) async {
        if (call.method == 'openDatabase') return {'id': 1};
        if (call.method == 'query') {
          return {
            'columns': ['ayah_key', 'text'],
            'rows': [
              ['2:255', '<p>$_urdu</p><p>$_urdu</p>'],
            ],
          };
        }
        return null;
      });
      final text = await TafseerManager.getSurah(2, _tafseer);
      expect(text[255], '$_urdu\n\n$_urdu');
    },
  );

  Future<void> buildRow(
    WidgetTester tester, {
    double scale = 1,
    bool bookmark = true,
    bool isPortionEnd = false,
    bool showArabic = true,
    VoidCallback? open,
    VoidCallback? compare,
    VoidCallback? onBookmark,
    ValueChanged<String>? toggle,
  }) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.blackDark.toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              TranslationAyahRow(
                item: _item,
                mushaf: 'madani',
                first: true,
                last: true,
                isFocused: true,
                isPortionEnd: isPortionEnd,
                isBookmarked: false,
                canBookmark: bookmark,
                translationsSeen: {'2:255'},
                collapsedTranslations: {},
                collapsedTafseers: {},
                onBookmark: onBookmark ?? () {},
                onToggleTranslation: toggle ?? (_) {},
                onToggleTafseer: toggle ?? (_) {},
                onOpenMushaf: open,
                onCompare: compare,
                preferences: TranslationPreferencesData(
                  translations: _item.translations.keys.toList(),
                  tafseers: _item.tafseers.keys.toList(),
                  showArabic: showArabic,
                  fontSize: 'Large',
                  arabicScript: 'uthmani',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'large print and RTL sources fit a narrow screen and preserve actions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(295, 540);
      addTearDown(tester.view.reset);
      final events = <String>[];
      await buildRow(
        tester,
        scale: 2,
        isPortionEnd: true,
        open: () => events.add('open'),
        compare: () => events.add('compare'),
        onBookmark: () => events.add('save'),
        toggle: events.add,
      );
      expect(find.text("End of reading"), findsOneWidget);
      for (final text in ['Arabic fixture', _urdu, 'اردو']) {
        expect(
          tester.widget<EditableText>(find.text(text)).textDirection,
          TextDirection.rtl,
        );
      }
      expect(
        tester.widget<EditableText>(find.text('English fixture')).textDirection,
        TextDirection.ltr,
      );
      expect(find.byTooltip('Reflect on 2:255'), findsOneWidget);
      expect(find.byTooltip('Practise from 2:255'), findsOneWidget);
      await tester.tap(find.byTooltip('Open 2:255 in Mushaf'));
      await tester.tap(find.byTooltip('Bookmark 2:255'));
      await tester.tap(find.byTooltip('Actions for 2:255'));
      await tester.pumpAndSettle();
      expect(find.text('Copy with tafsir'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      for (final label in [_translation, _tafseer, 'Compare similar ayahs']) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
      }
      expect(events, [
        'open',
        'save',
        '2:255:$_translation',
        '2:255:$_tafseer',
        'compare',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'text-only mode hides unavailable actions, practice starts at this ayah',
    (tester) async {
      await buildRow(tester, bookmark: false, showArabic: false);
      expect(find.byTooltip('Open 2:255 in Mushaf'), findsNothing);
      expect(find.byTooltip('Bookmark 2:255'), findsNothing);
      expect(find.text('Arabic fixture'), findsNothing);
      expect(find.text('Compare similar ayahs'), findsNothing);
      expect(find.text("End of reading"), findsNothing);
      await tester.tap(find.byTooltip('Practise from 2:255'));
      await tester.pumpAndSettle();
      final page = tester.widget<PracticePage>(find.byType(PracticePage));
      expect((page.surah, page.ayah, page.mushaf), (2, 255, 'madani'));
    },
  );

  testWidgets(
    'sharing anchors to the menu and never includes tafsir automatically',
    (tester) async {
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      Map? sent;
      messenger.setMockMethodCallHandler(channel, (call) async {
        sent = call.arguments as Map;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await buildRow(tester, showArabic: false);
      final menu = find.byTooltip('Actions for 2:255');
      final rect = tester.getRect(
        find.byWidgetPredicate((widget) => widget is PopupMenuButton),
      );
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share ayah'));
      await tester.pumpAndSettle();
      expect(sent!['text'], _item.citation(includeArabic: false));
      expect(sent!['originWidth'], rect.width);
      expect(sent!['originHeight'], rect.height);
      expect(sent!['originX'], rect.left);
      expect(sent!['originY'], rect.top);
    },
  );
}
