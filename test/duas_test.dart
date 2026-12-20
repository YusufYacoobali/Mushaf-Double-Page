import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/duas/dua_translation.dart';
import 'package:mushaf_two_page/duas/duas_page.dart';
import 'package:mushaf_two_page/duas/quran_duas.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/arabic_text_manager.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/translation_manager.dart';
import 'package:mushaf_two_page/utils/translation_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every dua has complete translations and maps to every Mushaf',
    () async {
      await PageAyahIndex.load();
      for (final source in TranslationManager.sources.keys) {
        await TranslationManager.loadSource(source);
      }
      final ids = <String>{};
      final ranges = <String>{};
      final titles = <String>{};
      final ayahs = <(int, int)>{};
      for (final topic in DuaTopic.values) {
        for (final dua in topic.duas) {
          expect(ids.add(dua.id), isTrue, reason: dua.id);
          expect(ranges.add(dua.reference), isTrue, reason: dua.reference);
          expect(titles.add(dua.title), isTrue, reason: dua.title);
          expect(dua.first, inInclusiveRange(1, dua.last));
          expect(dua.last, lessThanOrEqualTo(quranAyahCounts[dua.surah - 1]));
          for (var n = dua.first; n <= dua.last; n++) {
            ayahs.add((dua.surah, n));
            for (final edition in MushafEdition.all) {
              final page = PageAyahIndex.pageOfAyah(
                dua.surah,
                n,
                mushaf: edition.id,
              );
              expect(page, isNotNull, reason: '${edition.id} ${dua.surah}:$n');
            }
            for (final source in TranslationManager.sources.keys) {
              final text = TranslationManager.getSurah(
                dua.surah,
                source: source,
              );
              expect(
                text[n]?.trim(),
                isNotEmpty,
                reason: '$source ${dua.surah}:$n',
              );
            }
          }
        }
      }
      expect(ranges, hasLength(139));
      expect(ayahs, hasLength(256));
      expect(
        ids,
        containsAll([
          '1:5',
          '3:8',
          '18:10',
          '20:114',
          '20:25',
          '2:286',
          '28:24',
          '7:126',
          '17:24',
          '25:74',
          '3:38',
          '14:40',
          '7:23',
          '21:87',
          '23:118',
          '59:10',
          '113:1',
          '114:1',
          '23:97',
          '28:21',
          '2:201',
          '27:19',
          '2:127',
          '26:83',
        ]),
      );
    },
  );

  test(
    'each excerpt aligns with all six named sources, including continuations',
    () async {
      final excerpts = DuaTopic.values
          .expand((t) => t.duas)
          .where((d) => d.isExcerpt);
      expect(excerpts, hasLength(66));
      for (final source in TranslationManager.sources.keys) {
        await TranslationManager.loadSource(source);
        for (final dua in excerpts) {
          final reason = '$source ${dua.reference}';
          final full = TranslationManager.getSurah(dua.surah, source: source);
          final text = dua.translatedExcerpt(source, full);
          expect(text, isNotNull, reason: reason);
          expect(text!.keys, [
            for (int n = dua.excerptFirst; n <= dua.excerptLast; n++) n,
          ], reason: reason);
          for (final entry in text.entries) {
            final verse = full[entry.key]!;
            final words = entry.value;
            expect(words, isNotEmpty, reason: reason);
            expect(verse, contains(words), reason: reason);
            final start = verse.indexOf(words);
            if (dua.start == null) {
              expect(words, verse, reason: reason);
              continue;
            }
            if (entry.key == dua.excerptFirst) {
              expect(start, greaterThan(0), reason: reason);
              expect(
                [' ', '"', "'"],
                contains(verse[start - 1]),
                reason: reason,
              );
            } else {
              expect(
                ['', '"'],
                contains(verse.substring(0, start)),
                reason: reason,
              );
            }
            final tail = verse.substring(start + words.length);
            if (entry.key == dua.excerptLast && dua.stop != null) {
              expect(tail, isNotEmpty, reason: reason);
              expect(tail, matches(RegExp(r'^[ ,"،]')), reason: reason);
            } else {
              expect(['', '"', '" -', "' \""], contains(tail), reason: reason);
            }
            expect('"'.allMatches(words).length.isEven, isTrue, reason: reason);
          }

          if (dua.id == '2:286' && source == 'Saheeh International') {
            // This ayah has three 'Our Lord' invocations. All are part of the prayer.
            expect(text[286], startsWith('Our Lord, do not impose blame'));
            expect('Our Lord'.allMatches(text[286]!), hasLength(3));
          }
          if (dua.id == '21:87' && source == 'Saheeh International') {
            expect(
              text[87],
              'There is no deity except You; exalted are You. Indeed, I have been of the wrongdoers.',
            );
          }
        }
      }
    },
  );

  test('a missing or ambiguous boundary never guesses at a translation', () {
    const dua = QuranDua('Growth in knowledge', 20, 114, start: (15, 'رب'));
    const source = 'Saheeh International';
    expect(
      dua.translatedExcerpt('New source', {114: 'My Lord, increase'}),
      isNull,
    );
    expect(dua.translatedExcerpt(source, {114: 'Unknown opening'}), isNull);
    expect(
      dua.translatedExcerpt(source, {
        114: 'and say, My Lord, increase... My Lord, increase',
      }),
      isNull,
    );
    const multiple = QuranDua(
      'Refuge from devils',
      23,
      97,
      last: 98,
      start: (2, 'رب'),
    );
    expect(
      multiple.translatedExcerpt(source, {97: 'And say, "My Lord, I seek'}),
      isNull,
    );
    final prayer = DuaTopic.forgiveness.duas.singleWhere(
      (d) => d.id == '28:16',
    );
    for (final tail in [
      'truncated',
      'forgive me, forgive me.',
      'forgive men.',
    ]) {
      expect(
        prayer.translatedExcerpt(source, {
          16: 'He said, "My Lord, indeed $tail',
        }),
        isNull,
      );
    }
    expect(() => prayer.excerptAyah(16, 'قَالَ رَبِّ'), throwsFormatException);
  });

  test('requests end before the response in the same ayah', () async {
    const source = 'Saheeh International';
    await TranslationManager.loadSource(source);
    final all = DuaTopic.values.expand((t) => t.duas);
    for (final (id, end) in [
      ('2:126', 'and the Last Day.'),
      ('7:43', 'with the truth.'),
      ('7:155', 'we have turned back to You.'),
      ('21:112', 'in truth.'),
      ('28:16', 'so forgive me'),
    ]) {
      final prayer = all.singleWhere((d) => d.id == id);
      final full = TranslationManager.getSurah(prayer.surah, source: source);
      final last = prayer.excerptLast;
      final excerpt = prayer.translatedExcerpt(source, full)!;
      expect(excerpt[last], endsWith(end), reason: id);
      expect(full[last], isNot(endsWith(end)), reason: id);
    }
  });

  testWidgets('favourites sharing a starting ayah are independent', (t) async {
    SharedPreferences.setMockInitialValues({
      'quran_duas.favourite.2:127': true,
    });
    await t.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: const DuasPage(mushaf: 'madani'),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await t.ensureVisible(finder);
      await t.pumpAndSettle();
      await t.tap(finder);
      await t.pumpAndSettle();
    }

    await tap(find.text('Goodness').first);
    final original = find.byTooltip(
      'Remove Acceptance of our efforts from favourites',
    );
    expect(original, findsOneWidget);
    final longer = DuaTopic.goodness.duas.singleWhere((d) => d.last == 129);
    await tap(find.byTooltip('Add ${longer.title} to favourites'));
    await tap(original);
    await tap(find.text('Favourites').first);
    expect(find.text(longer.title), findsOneWidget);
    expect(find.text('Acceptance of our efforts'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('quran_duas.favourite.2:127-129'), isTrue);
    expect(prefs.containsKey('quran_duas.favourite.2:127'), isFalse);
  });

  testWidgets(
    'topic and favourites work at large sizes and survive reopening',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      Future<void> show(AppPalette palette) async {
        await t.pumpWidget(
          MaterialApp(
            theme: palette.toThemeData(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(2)),
              child: child!,
            ),
            home: const DuasPage(mushaf: 'indopak_tajweed'),
          ),
        );
        await t.pumpAndSettle();
      }

      Future<void> filter(String label) async {
        final chip = find.widgetWithText(ChoiceChip, label);
        await t.ensureVisible(chip);
        await t.pumpAndSettle();
        await t.tap(chip);
        await t.pumpAndSettle();
      }

      await show(AppPalette.blackDark);
      await t.tap(find.text('Topics'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Family'));
      await t.tap(find.text('Family'));
      await t.pumpAndSettle();
      expect(find.text('The straight path'), findsNothing);
      await t.tap(find.byTooltip('Add Mercy for parents to favourites'));
      await t.pumpAndSettle();
      expect(
        find.byTooltip('Remove Mercy for parents from favourites'),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox.shrink());
      await show(AppPalette.emerald);
      await filter('Favourites');
      expect(find.text('Mercy for parents'), findsOneWidget);
      expect(find.text('Comfort in family life'), findsNothing);
      await t.tap(find.byTooltip('Remove Mercy for parents from favourites'));
      await t.pumpAndSettle();
      expect(find.text('Browse all duas'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'the dua list keeps its place and topics stay reachable on rotation',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'quran_duas.favourite.1:5': 'damaged entry',
        'quran_duas.favourite.3:8': true,
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const DuasPage(mushaf: 'madani'),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.byTooltip('Remove Steadfast hearts from favourites'),
        findsOneWidget,
      );
      await t.drag(find.byType(ListView), const Offset(0, -560));
      await t.pumpAndSettle();
      ScrollPosition position() => t
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      final oldPosition = position().pixels;
      expect(oldPosition, greaterThan(0));
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(position().pixels, closeTo(oldPosition, 1));
      final topic = find.text('Reflection').first;
      await t.ensureVisible(topic);
      await t.pumpAndSettle();
      expect(topic.hitTestable(), findsOneWidget);
      await t.tap(topic);
      await t.pumpAndSettle();
      expect(position().pixels, 0);
      expect(find.text('Reflecting on the Quran'), findsOneWidget);
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      expect(find.text('Reflecting on the Quran'), findsOneWidget);
      expect(find.text('The straight path'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'reading uses all ayahs, changes source locally and jumps to the first',
    (t) async {
      // Only native SQLite is stubbed. Both translations come from the bundle.
      const full =
          'فَتَعٰلَي اللّٰهُ الْمَلِكُ الْحَقُّۚ وَلَا تَعْجَلْ بِالْقُرْاٰنِ مِنْ قَبْلِ اَنْ يُّقْضٰٓي اِلَيْكَ وَحْيُهٗؗ وَقُلْ رَّبِّ زِدْنِيْ عِلْمًا ۝١١٤';
      const urdu = 'Fateh Jalandhry (Urdu)';
      const english = 'Muhammad M. Pickthall';
      const transliteration = 'English Transliteration';
      SharedPreferences.setMockInitialValues({
        'trans_selected': <String>[urdu],
        'font_size': 'Large',
        'arabic_script': 'indopak',
      });
      final dir = await t.runAsync(
        () => Directory.systemTemp.createTemp('duas'),
      );
      addTearDown(() => dir!.delete(recursive: true));
      databaseFactory = databaseFactorySqflitePlugin;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const sqlite = MethodChannel('com.tekartik.sqflite');
      final messenger = binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => dir!.path);
      messenger.setMockMethodCallHandler(sqlite, (call) async {
        if (call.method == 'openDatabase') return {'id': 1};
        if (call.method == 'query') {
          return {
            'columns': ['ayah', 'text'],
            'rows': [
              if (call.arguments['arguments'][0] == 20)
                [114, full]
              else
                for (var i = 1; i <= 9; i++) [i, 'Arabic fixture $i'],
            ],
          };
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(sqlite, null);
      });
      await t.runAsync(() async {
        await TranslationManager.loadSource(urdu);
        await TranslationManager.loadSource(english);
        await TranslationManager.loadSource(transliteration);
        await ArabicTextManager.getSurah(20, source: 'indopak');
        await ArabicTextManager.getSurah(1, source: 'indopak');
        await ArabicTextManager.getSurah(3, source: 'indopak');
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      (int, int)? result;
      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.blackDark.toThemeData(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.push<(int, int)>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DuasPage(mushaf: 'madani'),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final finder = find.text(label);
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pump();
        // The shared SQLite cache was populated by runAsync. Allow listeners
        // on its cached future to resolve in that zone before settling.
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pumpAndSettle();
      }

      await tap('Open');
      await tap('Growth in knowledge');
      final urduFull = TranslationManager.getSurah(20, source: urdu)[114]!;
      expect(find.text('رَّبِّ زِدْنِيْ عِلْمًا ۝١١٤'), findsOneWidget);
      expect(find.text(urduFull), findsNothing);
      const urduExcerpt = 'میرے پروردگار مجھے اور زیادہ علم دے';
      expect(
        t.widget<EditableText>(find.text(urduExcerpt)).textDirection,
        TextDirection.rtl,
      );
      await tap(urdu);
      await tap(english);
      expect(find.text('My Lord! Increase me in knowledge.'), findsOneWidget);
      expect(find.text(urduExcerpt), findsNothing);
      await tap(english);
      await tap(urdu);
      await tap('Full ayah');
      expect(find.text(urduExcerpt), findsNothing);
      expect(find.text(full), findsOneWidget);
      expect(find.text(urduFull), findsOneWidget);
      await tap('Read in context');
      expect(result, (20, 114));
      await tap('Open');
      await tap('The straight path');
      expect(find.textContaining('References count Bismillah'), findsOneWidget);
      expect(find.textContaining('· 1:5–7'), findsOneWidget);
      expect(find.text('Arabic fixture 1'), findsNothing);
      await tap('Full ayahs');
      expect(find.textContaining('· 1:1–7'), findsOneWidget);
      expect(find.text('Arabic fixture 1'), findsOneWidget);
      await tap('Read in context');
      expect(result, (1, 1));
      await tap('Open');
      await tap('The straight path');
      for (var i = 5; i <= 7; i++) {
        final arabic = t.widget<Text>(find.text('Arabic fixture $i'));
        expect(arabic.style!.fontFamily, 'IndoPak');
        expect(arabic.textDirection, TextDirection.rtl);
        final text = TranslationManager.getSurah(1, source: urdu)[i]!;
        expect(
          t.widget<EditableText>(find.text(text)).textDirection,
          TextDirection.rtl,
        );
      }
      await tap(urdu);
      await tap(english);
      expect((await TranslationPreferences.load()).translations, [urdu]);
      final text = TranslationManager.getSurah(1, source: english)[5]!;
      expect(
        t.widget<EditableText>(find.text(text)).textDirection,
        TextDirection.ltr,
      );
      final firstAyah = find.text('Arabic fixture 5');
      final sizeWithTranslation = t.widget<Text>(firstAyah).style!.fontSize!;
      for (final label in ['Hide translation', 'Show translation']) {
        final control = find.byTooltip(label);
        await t.ensureVisible(control);
        await t.pumpAndSettle();
        await t.tap(control);
        await t.pumpAndSettle();
        expect(
          find.text(text),
          label.startsWith('Hide') ? findsNothing : findsOneWidget,
        );
        final arabic = t.widget<Text>(firstAyah);
        expect(arabic.textDirection, TextDirection.rtl);
        expect(arabic.style!.fontFamily, 'IndoPak');
        expect(
          arabic.style!.fontSize,
          label.startsWith('Hide')
              ? greaterThan(sizeWithTranslation)
              : equals(sizeWithTranslation),
        );
      }
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      for (final action in ['Next dua', 'Previous dua']) {
        final button = find.byTooltip(action);
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        // Two taps before a frame must not skip a prayer or step below zero.
        await t.tap(button);
        await t.tap(button);
        await t.pump();
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pumpAndSettle();
        expect(
          find.text(
            action == 'Next dua' ? 'Steadfast hearts' : 'The straight path',
          ),
          findsOneWidget,
        );
        expect(find.text(english), findsOneWidget);
      }
      await tap('Read in context');
      expect(result, (1, 5));

      // Start a favourites session, remove its first dua and turn the device.
      // The current dua stays in place until the reader chooses the next one.
      Future<void> control(String tooltip) async {
        final button = find.byTooltip(tooltip);
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pump();
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pumpAndSettle();
      }

      await tap('Open');
      await control('Add The straight path to favourites');
      await control('Add Steadfast hearts to favourites');
      await tap('Favourites');
      await tap('Read favourites · 2');
      await control('Remove The straight path from favourites');
      expect(find.text('The straight path'), findsOneWidget);
      await tap(urdu);
      await tap(transliteration);
      await control('Hide transliteration');
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      await control('Next dua');
      expect(find.text('Steadfast hearts'), findsOneWidget);
      expect(find.text('Show transliteration'), findsOneWidget);
      await control('Show transliteration');
      expect(
        find.text(TranslationManager.getSurah(3, source: transliteration)[8]!),
        findsOneWidget,
      );
      expect((await TranslationPreferences.load()).translations, [urdu]);
      await tap('Read in context');
      expect(result, (3, 8));
      await tap('Open');
      await tap('Favourites');
      expect(find.text('Read favourites · 1'), findsOneWidget);
      expect(find.text('The straight path'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
