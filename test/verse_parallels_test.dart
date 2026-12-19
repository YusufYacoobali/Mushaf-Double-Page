import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/parallels/parallel_index.dart';
import 'package:mushaf_two_page/parallels/verse_parallels.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/juz_quarters.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Verbatim text from assets/arabic-text/uthmani.db, queried by surah and ayah.
// Stub the SQLite platform call only. Use real index, page and font assets.
const _verses = <int, Map<int, String>>{
  2: {
    48: 'وَٱتَّقُوا۟ يَوْمًا لَّا تَجْزِى نَفْسٌ عَن نَّفْسٍ شَيْـًٔا وَلَا يُقْبَلُ مِنْهَا شَفَـٰعَةٌ وَلَا يُؤْخَذُ مِنْهَا عَدْلٌ وَلَا هُمْ يُنصَرُونَ',
    58: 'وَإِذْ قُلْنَا ٱدْخُلُوا۟ هَـٰذِهِ ٱلْقَرْيَةَ فَكُلُوا۟ مِنْهَا حَيْثُ شِئْتُمْ رَغَدًا وَٱدْخُلُوا۟ ٱلْبَابَ سُجَّدًا وَقُولُوا۟ حِطَّةٌ نَّغْفِرْ لَكُمْ خَطَـٰيَـٰكُمْ ۚ وَسَنَزِيدُ ٱلْمُحْسِنِينَ',
    123:
        'وَٱتَّقُوا۟ يَوْمًا لَّا تَجْزِى نَفْسٌ عَن نَّفْسٍ شَيْـًٔا وَلَا يُقْبَلُ مِنْهَا عَدْلٌ وَلَا تَنفَعُهَا شَفَـٰعَةٌ وَلَا هُمْ يُنصَرُونَ',
  },
  7: {
    112: 'يَأْتُوكَ بِكُلِّ سَـٰحِرٍ عَلِيمٍ',
    161:
        'وَإِذْ قِيلَ لَهُمُ ٱسْكُنُوا۟ هَـٰذِهِ ٱلْقَرْيَةَ وَكُلُوا۟ مِنْهَا حَيْثُ شِئْتُمْ وَقُولُوا۟ حِطَّةٌ وَٱدْخُلُوا۟ ٱلْبَابَ سُجَّدًا نَّغْفِرْ لَكُمْ خَطِيٓـَٔـٰتِكُمْ ۚ سَنَزِيدُ ٱلْمُحْسِنِينَ',
  },
  18: {
    72: 'قَالَ أَلَمْ أَقُلْ إِنَّكَ لَن تَسْتَطِيعَ مَعِىَ صَبْرًا',
    75: '۞ قَالَ أَلَمْ أَقُل لَّكَ إِنَّكَ لَن تَسْتَطِيعَ مَعِىَ صَبْرًا',
  },
  26: {37: 'يَأْتُوكَ بِكُلِّ سَحَّارٍ عَلِيمٍ'},
  55: {
    13: 'فَبِأَىِّ ءَالَآءِ رَبِّكُمَا تُكَذِّبَانِ',
    14: 'خَلَقَ ٱلْإِنسَـٰنَ مِن صَلْصَـٰلٍ كَٱلْفَخَّارِ',
    16: 'فَبِأَىِّ ءَالَآءِ رَبِّكُمَا تُكَذِّبَانِ',
    17: 'رَبُّ ٱلْمَشْرِقَيْنِ وَرَبُّ ٱلْمَغْرِبَيْنِ',
    18: 'فَبِأَىِّ ءَالَآءِ رَبِّكُمَا تُكَذِّبَانِ',
    19: 'مَرَجَ ٱلْبَحْرَيْنِ يَلْتَقِيَانِ',
  },
  113: {1: 'قُلْ أَعُوذُ بِرَبِّ ٱلْفَلَقِ'},
  114: {1: 'قُلْ أَعُوذُ بِرَبِّ ٱلنَّاسِ'},
};

const _edition = 'madani_1441h_15';
String _verse(VerseReference v) => _verses[v.$1]![v.$2]!;
Future<Map<int, String>> _load(int s) async => _verses[s]!;
Finder _displayed(VerseReference v) => find.byWidgetPredicate(
  (w) => w is Text && w.textSpan?.toPlainText() == _verse(v),
);

// The static index was loaded outside the widget test's fake clock. Allow
// its cached Future to deliver the result before settling loading indicators.
Future<void> _settleIndex(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Widget _app(Widget page, {double scale = 1}) => MaterialApp(
  theme: AppPalette.blackDark.toThemeData(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: page,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ParallelIndex index;
  setUpAll(() async {
    index = await ParallelIndex.load();
    await PageAyahIndex.ensureLoaded(_edition);
    await (FontLoader('Inter')..addFont(
          rootBundle.load('assets/fonts/Inter-VariableFont_opsz,wght.ttf'),
        ))
        .load();
    await (FontLoader(
      'Uthmani2',
    )..addFont(rootBundle.load('assets/fonts/uthmani2.ttf'))).load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the bundled index only suggests other valid, unique references', () {
    expect(index.matches((2, 58)), contains((7, 161)));
    expect(index.matches((55, 13)), hasLength(6));
    expect(index.matches((7, 107)), isNot(contains((26, 32))));
    expect(index.matches((7, 108)), contains((26, 33)));
    for (var s = 1; s <= quranAyahCounts.length; s++) {
      for (var a = 1; a <= quranAyahCounts[s - 1]; a++) {
        final matches = index.matches((s, a));
        if (matches.isEmpty) continue;
        expect(matches.length, lessThanOrEqualTo(6));
        expect(matches.toSet(), hasLength(matches.length));
        expect(matches, isNot(contains((s, a))));
        for (final (surah, ayah) in matches) {
          expect(surah, inInclusiveRange(1, 114));
          expect(ayah, inInclusiveRange(1, quranAyahCounts[surah - 1]));
        }
      }
    }
  });

  test(
    'comparison spans preserve every mark, word and space on both sides',
    () {
      for (final (a, b) in [
        ((2, 48), (2, 123)),
        ((2, 58), (7, 161)),
        ((18, 72), (18, 75)),
        ((55, 13), (55, 16)),
      ]) {
        final (left, right) = ComparedText.align(_verse(a), _verse(b));
        for (final (pair, source) in [(left, a), (right, b)]) {
          expect(pair.spans.map((s) => s.text).join(), _verse(source));
          for (final span in pair.spans.where((s) => s.different)) {
            expect(_verse(source).split(' '), contains(span.text));
            expect(ComparedText.fold(span.text), isNotEmpty);
          }
        }
      }
      final (left, right) = ComparedText.align(
        _verse((18, 72)),
        _verse((18, 75)),
      );
      expect(left.spans.where((s) => s.different), isEmpty);
      expect(
        right.spans.where((s) => s.different).single.text,
        _verse((18, 75)).split(' ')[4],
      );
      expect(ComparedText.fold('ـَٔ'), 'ء');
    },
  );

  testWidgets(
    'recall hides each ayah independently and context returns the other reference',
    (tester) async {
      VerseReference? result;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.push<VerseReference>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const VerseParallels(
                        start: (7, 112),
                        mushaf: _edition,
                        loadSurah: _load,
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await _settleIndex(tester);
      for (final v in [(7, 112), (26, 37)]) {
        final text = tester.widget<Text>(_displayed(v));
        expect(text.textDirection, TextDirection.rtl);
        final spans = (text.textSpan! as TextSpan).children!
            .whereType<TextSpan>();
        expect(
          spans
              .where((span) => span.style?.backgroundColor != null)
              .single
              .text,
          _verse(v).split(' ')[2],
        );
      }
      await _tap(tester, find.text('Test my recall'));
      expect(_displayed((7, 112)), findsNothing);
      expect(_displayed((26, 37)), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Reveal ayah for 26:37'));
      expect(_displayed((7, 112)), findsNothing);
      expect(_displayed((26, 37)), findsOneWidget);
      await _tap(tester, find.text('Hide'));
      expect(_displayed((26, 37)), findsNothing);
      await _tap(tester, find.text('Show both'));
      expect(_displayed((7, 112)), findsOneWidget);
      expect(_displayed((26, 37)), findsOneWidget);
      await _tap(tester, find.byTooltip('Read 26:37 in context'));
      expect(result, (26, 37));
    },
  );

  testWidgets(
    'refrains reveal different next ayahs and reset on comparison changes',
    (tester) async {
      await tester.pumpWidget(
        _app(const VerseParallels(start: (55, 13), loadSurah: _load)),
      );
      await _settleIndex(tester);
      expect(_displayed((55, 13)), findsNWidgets(2));
      expect(find.byIcon(Icons.menu_book_rounded), findsNothing);
      expect(find.text('Test my recall'), findsNothing);
      expect(find.text('Match 1 of 6'), findsOneWidget);
      expect(find.text('Reveal next ayah'), findsNWidgets(2));
      await _tap(tester, find.bySemanticsLabel('First word for 55:13'));
      final hint = find.text(_verse((55, 14)).split(' ').first);
      expect(hint, findsOneWidget);
      expect(find.text(_verse((55, 14))), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Reveal next ayah for 55:13'));
      expect(hint, findsNothing);
      expect(find.text(_verse((55, 14))), findsOneWidget);
      expect(find.text(_verse((55, 17))), findsNothing);
      await _tap(tester, find.text('Reveal next ayah'));
      expect(find.text(_verse((55, 17))), findsOneWidget);
      await _tap(tester, find.byTooltip('Next comparison'));
      expect(find.text('Match 2 of 6'), findsOneWidget);
      expect(find.text(_verse((55, 14))), findsNothing);
      expect(find.text(_verse((55, 17))), findsNothing);
      await _tap(tester, find.text('Reveal next ayah').last);
      expect(find.text(_verse((55, 19))), findsOneWidget);
      // Both activations can hit the same button before the next frame.
      final previous = find.byTooltip('Previous comparison');
      await tester.ensureVisible(previous);
      await tester.pumpAndSettle();
      await tester.tap(previous);
      await tester.tap(previous);
      await tester.pumpAndSettle();
      expect(find.text('Match 1 of 6'), findsOneWidget);
      expect(find.text('Reveal next ayah'), findsNWidgets(2));
    },
  );

  testWidgets(
    'small display with large type allows page choices and recall through rotation',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'font_size': 'Large',
        'arabic_script': 'indopak',
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      final page = PageAyahIndex.pageOfAyah(113, 1, mushaf: _edition)!;
      await tester.pumpWidget(
        _app(
          VerseParallels(
            start: (112, 1),
            page: page,
            mushaf: _edition,
            loadSurah: _load,
          ),
          scale: 2,
        ),
      );
      await _settleIndex(tester);
      expect(find.widgetWithText(ChoiceChip, '112:1'), findsNothing);
      await _tap(tester, find.widgetWithText(ChoiceChip, '114:1'));
      final arabic = tester.widget<Text>(_displayed((114, 1)));
      expect(arabic.style!.fontFamily, 'Uthmani2');
      expect(arabic.style!.fontSize, greaterThanOrEqualTo(26));
      await _tap(tester, find.text('Test my recall'));
      await _tap(tester, find.text('Reveal ayah').last);
      expect(_displayed((113, 1)), findsOneWidget);
      expect(_displayed((114, 1)), findsNothing);
      tester.view.physicalSize = const Size(568, 320);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Hide'));
      expect(_displayed((113, 1)), findsNothing);
    },
  );

  testWidgets(
    'practice hides an unmatched action while the full view offers examples',
    (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Column(
              children: [
                CompareAction(verse: (112, 1)),
                CompareAction(verse: (7, 112)),
              ],
            ),
          ),
        ),
      );
      await _settleIndex(tester);
      expect(find.text('Compare similar ayahs'), findsOneWidget);
      await tester.pumpWidget(
        _app(const VerseParallels(start: (112, 1), loadSurah: _load)),
      );
      await _settleIndex(tester);
      expect(find.textContaining('No close match'), findsOneWidget);
      expect(_displayed((2, 48)), findsOneWidget);
      await _tap(tester, find.widgetWithText(ChoiceChip, '7:112'));
      expect(_displayed((7, 112)), findsOneWidget);
      expect(_displayed((2, 48)), findsNothing);
    },
  );

  testWidgets(
    'missing continuation is recoverable without showing the wrong answer',
    (tester) async {
      var loads = 0;
      await tester.pumpWidget(
        _app(
          VerseParallels(
            start: (55, 13),
            loadSurah: (s) async {
              loads++;
              final verses = Map.of(_verses[s]!);
              if (loads == 1) verses.remove(17);
              if (loads == 2) verses[17] = '  ';
              return verses;
            },
          ),
        ),
      );
      await _settleIndex(tester);
      expect(find.text('Reveal next ayah'), findsNothing);
      await _tap(tester, find.textContaining('Try again'));
      expect(find.text('Reveal next ayah'), findsNothing);
      expect(_displayed((55, 13)), findsNothing);
      await _tap(tester, find.textContaining('Try again'));
      expect(loads, 3);
      expect(find.text('Reveal next ayah'), findsNWidgets(2));
    },
  );

  test('openings use original marks and never expose a complete verse', () {
    final (a, b) = ComparedText.align(_verse((18, 72)), _verse((18, 75)));
    expect(ComparedText.commonOpening(a, b), (
      _verse((18, 72)).split(' ').take(3).join(' '),
      _verse((18, 75)).split(' ').take(4).join(' '),
    ));
    expect(ComparedText.commonOpening(a, a), isNull);
    expect(
      ComparedText.commonOpening(a, ComparedText(a.words.first[0]!)),
      isNull,
    );
    expect(
      ComparedText.commonOpening(a, ComparedText(_verse((55, 14)))),
      isNull,
    );
  });

  testWidgets('two prompts stop at the divergence and survive rotation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        const VerseParallels(start: (7, 112), loadSurah: _load),
        scale: 1.25,
      ),
    );
    await _settleIndex(tester);
    expect(
      tester.getCenter(_displayed((7, 112))).dx,
      greaterThan(tester.getCenter(_displayed((26, 37))).dx),
    );
    await _tap(tester, find.text('Test my recall'));
    await _tap(tester, find.text('Show openings'));
    final shared = find.text(_verse((7, 112)).split(' ').take(2).join(' '));
    expect(shared, findsNWidgets(2));
    expect(_displayed((7, 112)), findsNothing);
    expect(_displayed((26, 37)), findsNothing);
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    expect(shared, findsNWidgets(2));
    await _tap(tester, find.bySemanticsLabel('Reveal ayah for 26:37'));
    expect(shared, findsOneWidget);
    expect(_displayed((7, 112)), findsNothing);
    expect(_displayed((26, 37)), findsOneWidget);
    await _tap(tester, find.text('Hide openings'));
    expect(shared, findsNothing);
    expect(_displayed((26, 37)), findsOneWidget);
    expect(_displayed((7, 112)), findsNothing);
  });

  testWidgets(
    'landscape keeps the first word and revealed continuation in reach',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(844, 390);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          const VerseParallels(
            start: (55, 13),
            mushaf: _edition,
            loadSurah: _load,
          ),
        ),
      );
      await _settleIndex(tester);
      await _tap(tester, find.bySemanticsLabel('First word for 55:13'));
      expect(find.text('Hide hint').hitTestable(), findsOneWidget);
      await _tap(tester, find.bySemanticsLabel('Reveal next ayah for 55:13'));
      expect(find.text(_verse((55, 14))).hitTestable(), findsOneWidget);
      expect(find.text('Hide').hitTestable(), findsOneWidget);
      expect(find.text(_verse((55, 17))), findsNothing);
    },
  );

  testWidgets('revealing both individually replaces hints with a fresh retry', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const VerseParallels(start: (7, 112), loadSurah: _load)),
    );
    await _settleIndex(tester);
    await _tap(tester, find.text('Test my recall'));
    await _tap(tester, find.text('Show openings'));
    for (final reference in ['7:112', '26:37']) {
      await _tap(tester, find.bySemanticsLabel('Reveal ayah for $reference'));
    }
    expect(_displayed((7, 112)), findsOneWidget);
    expect(_displayed((26, 37)), findsOneWidget);
    expect(find.text('Hide openings'), findsNothing);
    expect(find.text('Show both'), findsNothing);
    await _tap(tester, find.text('Try again'));
    expect(_displayed((7, 112)), findsNothing);
    expect(_displayed((26, 37)), findsNothing);
    expect(find.text('Show openings'), findsOneWidget);
    expect(find.text('Reveal ayah'), findsNWidgets(2));
  });

  testWidgets(
    'short comparisons share a readable scale and stay paired across rotation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          const VerseParallels(
            start: (7, 112),
            mushaf: _edition,
            loadSurah: _load,
          ),
        ),
      );
      await _settleIndex(tester);
      for (final size in [
        const Size(390, 844),
        const Size(844, 390),
        const Size(390, 844),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        final first = _displayed((7, 112)).hitTestable();
        final second = _displayed((26, 37)).hitTestable();
        final a = tester.widget<Text>(first);
        final b = tester.widget<Text>(second);
        expect(a.style!.fontSize, 25);
        expect(b.style!.fontSize, a.style!.fontSize);
        expect(a.textAlign, TextAlign.right);
        expect(b.textAlign, TextAlign.right);
        expect(a.textDirection, TextDirection.rtl);
        expect(b.textDirection, TextDirection.rtl);
        final left = tester.getCenter(second);
        final right = tester.getCenter(first);
        if (size.width > size.height) {
          expect(right.dy, closeTo(left.dy, 1));
          expect(
            tester.getRect(first).left,
            greaterThan(tester.getRect(second).right),
          );
          expect(right.dx, greaterThan(left.dx));
        } else {
          expect(
            tester.getRect(second).top,
            greaterThan(tester.getRect(first).bottom),
          );
        }
      }
    },
  );
}
