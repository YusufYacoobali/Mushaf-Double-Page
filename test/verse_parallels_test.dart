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
const _refrain = 'فَبِأَىِّ ءَالَآءِ رَبِّكُمَا تُكَذِّبَانِ';
const _verses = <int, Map<int, String>>{
  2: {
    40: 'يَـٰبَنِىٓ إِسْرَٰٓءِيلَ ٱذْكُرُوا۟ نِعْمَتِىَ ٱلَّتِىٓ أَنْعَمْتُ عَلَيْكُمْ وَأَوْفُوا۟ بِعَهْدِىٓ أُوفِ بِعَهْدِكُمْ وَإِيَّـٰىَ فَٱرْهَبُونِ',
    47: 'يَـٰبَنِىٓ إِسْرَٰٓءِيلَ ٱذْكُرُوا۟ نِعْمَتِىَ ٱلَّتِىٓ أَنْعَمْتُ عَلَيْكُمْ وَأَنِّى فَضَّلْتُكُمْ عَلَى ٱلْعَـٰلَمِينَ',
    122:
        'يَـٰبَنِىٓ إِسْرَٰٓءِيلَ ٱذْكُرُوا۟ نِعْمَتِىَ ٱلَّتِىٓ أَنْعَمْتُ عَلَيْكُمْ وَأَنِّى فَضَّلْتُكُمْ عَلَى ٱلْعَـٰلَمِينَ',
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
  15: {5: 'مَّا تَسْبِقُ مِنْ أُمَّةٍ أَجَلَهَا وَمَا يَسْتَـْٔخِرُونَ'},
  23: {43: 'مَا تَسْبِقُ مِنْ أُمَّةٍ أَجَلَهَا وَمَا يَسْتَـْٔخِرُونَ'},
  18: {
    67: 'قَالَ إِنَّكَ لَن تَسْتَطِيعَ مَعِىَ صَبْرًا',
    72: 'قَالَ أَلَمْ أَقُلْ إِنَّكَ لَن تَسْتَطِيعَ مَعِىَ صَبْرًا',
    75: '۞ قَالَ أَلَمْ أَقُل لَّكَ إِنَّكَ لَن تَسْتَطِيعَ مَعِىَ صَبْرًا',
  },
  26: {37: 'يَأْتُوكَ بِكُلِّ سَحَّارٍ عَلِيمٍ'},
  55: {
    13: _refrain,
    14: 'خَلَقَ ٱلْإِنسَـٰنَ مِن صَلْصَـٰلٍ كَٱلْفَخَّارِ',
    16: _refrain,
    18: _refrain,
    21: _refrain,
    23: _refrain,
    25: _refrain,
    28: _refrain,
    30: _refrain,
    32: _refrain,
    34: _refrain,
    36: _refrain,
    38: _refrain,
    40: _refrain,
    42: _refrain,
    45: _refrain,
    47: _refrain,
    49: _refrain,
    51: _refrain,
    53: _refrain,
    55: _refrain,
    57: _refrain,
    59: _refrain,
    61: _refrain,
    63: _refrain,
    65: _refrain,
    67: _refrain,
    69: _refrain,
    71: _refrain,
    73: _refrain,
    75: _refrain,
    77: _refrain,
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
    expect(index.matches((55, 13)), hasLength(30));
    expect(index.matches((7, 107)), isNot(contains((26, 32))));
    expect(index.matches((7, 108)), contains((26, 33)));
    for (var s = 1; s <= quranAyahCounts.length; s++) {
      for (var a = 1; a <= quranAyahCounts[s - 1]; a++) {
        final matches = index.matches((s, a));
        if (matches.isEmpty) continue;
        expect(matches.toSet(), hasLength(matches.length));
        expect(matches, isNot(contains((s, a))));
        for (final (surah, ayah) in matches) {
          expect(index.matches((surah, ayah)), contains((s, a)));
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
    '55:42 shows the complete Arabic for all 30 matches in Quran order',
    (tester) async {
      var loads = 0;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final refrains = Map.of(_verses[55]!)
        ..removeWhere((_, text) => text != _refrain);
      final ranked = index.matches((55, 42)).toList();
      await tester.pumpWidget(
        _app(
          VerseParallels(
            start: (55, 42),
            mushaf: _edition,
            loadSurah: (s) async {
              loads++;
              expect(s, 55);
              return refrains;
            },
          ),
        ),
      );
      await _settleIndex(tester);
      expect(find.text('55:42 · 30 matches'), findsOneWidget);
      expect(find.text('These ayahs share the same wording.'), findsOneWidget);
      expect(find.text('Test my recall'), findsOneWidget);
      expect(find.text('Reveal next ayah'), findsNothing);
      expect(find.text('First word'), findsNothing);
      expect(find.byType(Scrollable), findsOneWidget);
      expect(
        find.byTooltip('Read 55:13 in context').hitTestable(),
        findsOneWidget,
      );
      expect(find.byTooltip('Read 55:42 in context'), findsNothing);
      final order = refrains.keys.toList()..sort();
      expect(order, hasLength(31));
      var previous = -1.0;
      for (final ayah in order) {
        final link = find.byTooltip('Read 55:$ayah in context');
        await tester.scrollUntilVisible(link, 180);
        await tester.pumpAndSettle();
        final top =
            tester.getTopLeft(link).dy +
            Scrollable.of(tester.element(link)).position.pixels;
        expect(top, greaterThan(previous), reason: '55:$ayah');
        previous = top;
        final card = find
            .ancestor(of: link, matching: find.byType(Column))
            .first;
        final text = tester.widget<Text>(
          find.descendant(of: card, matching: _displayed((55, ayah))),
        );
        expect(text.textDirection, TextDirection.rtl);
        final words = (text.textSpan! as TextSpan).children!
            .whereType<TextSpan>();
        expect(
          words.any((word) => word.style?.backgroundColor != null),
          isFalse,
        );
      }
      expect(loads, 1);
      expect(index.matches((55, 42)), ranked);
    },
  );

  testWidgets('one source is compared with all variants at once', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const VerseParallels(
          start: (18, 72),
          mushaf: _edition,
          loadSurah: _load,
        ),
      ),
    );
    await _settleIndex(tester);
    final verses = [(18, 72), (18, 75), (18, 67)];
    for (final verse in verses) {
      expect(_displayed(verse), findsOneWidget);
      expect(
        find.byTooltip('Read ${reference(verse)} in context'),
        findsOneWidget,
      );
    }
    // The selected ayah belongs between the others. Wide screens read
    // right to left on the first row, then continue on the next row.
    final first = tester.getRect(_displayed((18, 67)));
    final second = tester.getRect(_displayed((18, 72)));
    final last = tester.getRect(_displayed((18, 75)));
    expect(first.left, greaterThan(second.right));
    expect(last.top, greaterThan(first.bottom));
    final source = tester.widget<Text>(_displayed(verses.first));
    final spans = (source.textSpan! as TextSpan).children!
        .whereType<TextSpan>();
    expect(
      spans
          .where((span) => span.style?.backgroundColor != null)
          .map((s) => s.text),
      _verse((18, 72)).split(' ').skip(1).take(2),
    );
    await _tap(tester, find.text('Test my recall'));
    expect(find.text('Reveal ayah'), findsNWidgets(3));
    await _tap(tester, find.bySemanticsLabel('Reveal ayah for 18:67'));
    expect(_displayed((18, 67)), findsOneWidget);
    expect(_displayed((18, 72)), findsNothing);
    expect(_displayed((18, 75)), findsNothing);
    await _tap(tester, find.text('Show all'));
    for (final verse in verses) {
      expect(_displayed(verse), findsOneWidget);
    }
  });

  testWidgets('opening the later surah still puts the earlier surah first', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        const VerseParallels(
          start: (26, 37),
          mushaf: _edition,
          loadSurah: _load,
        ),
      ),
    );
    await _settleIndex(tester);
    expect(find.text('26:37 · 1 match'), findsOneWidget);
    expect(
      tester.getRect(_displayed((7, 112))).bottom,
      lessThan(tester.getRect(_displayed((26, 37))).top),
    );
    await _tap(tester, find.text('Test my recall'));
    await _tap(tester, find.bySemanticsLabel('Reveal ayah for 26:37'));
    expect(_displayed((26, 37)), findsOneWidget);
    expect(_displayed((7, 112)), findsNothing);
  });

  testWidgets('verbatim vocalisation is preserved for matching tokens', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const VerseParallels(start: (15, 5), loadSurah: _load)),
    );
    await _settleIndex(tester);
    expect(_verse((15, 5)), isNot(_verse((23, 43))));
    expect(_displayed((15, 5)), findsOneWidget);
    expect(_displayed((23, 43)), findsOneWidget);
    expect(find.text('Reveal next ayah'), findsNothing);
    expect(find.text('Test my recall'), findsOneWidget);
  });

  testWidgets('exact matches and variants share the same recall controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const VerseParallels(start: (2, 47), loadSurah: _load)),
    );
    await _settleIndex(tester);
    expect(_displayed((2, 47)), findsNWidgets(2));
    expect(_displayed((2, 40)), findsOneWidget);
    expect(
      find.text('Gold marks changes in wording or order.'),
      findsOneWidget,
    );
    expect(find.text('Reveal next ayah'), findsNothing);
    await _tap(tester, find.text('Test my recall'));
    expect(_displayed((2, 47)), findsNothing);
    expect(_displayed((2, 40)), findsNothing);
    await _tap(tester, find.bySemanticsLabel('Reveal ayah for 2:122'));
    expect(_displayed((2, 122)), findsOneWidget);
    expect(find.text(_verse((2, 123)), findRichText: true), findsNothing);
    expect(find.text('Try again'), findsNothing);
    await _tap(tester, find.bySemanticsLabel('Reveal ayah for 2:40'));
    expect(_displayed((2, 40)), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Reveal ayah for 2:47'));
    expect(_displayed((2, 47)), findsNWidgets(2));
    await tester.scrollUntilVisible(find.text('Try again'), -120);
    await _tap(tester, find.text('Try again'));
    expect(_displayed((2, 40)), findsNothing);
    expect(_displayed((2, 47)), findsNothing);
  });

  testWidgets('recall offers opening hints only for remaining eligible ayahs', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const VerseParallels(start: (2, 47), loadSurah: _load)),
    );
    await _settleIndex(tester);
    await _tap(tester, find.text('Test my recall'));
    await _tap(tester, find.text('Show openings'));
    for (final ref in ['2:40', '2:47']) {
      await _tap(tester, find.bySemanticsLabel('Reveal ayah for $ref'));
    }
    // The remaining match is identical and cannot offer a partial hint.
    await tester.scrollUntilVisible(find.text('Show all'), -150);
    await tester.pumpAndSettle();
    expect(find.text('Hide openings'), findsNothing);
    expect(find.text('Show openings'), findsNothing);
    expect(find.text('Recite the missing ayahs from memory.'), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Hide for 2:40'));
    expect(find.text('Hide openings'), findsOneWidget);
  });

  testWidgets('small display with large type allows recall through rotation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'font_size': 'Large',
      'arabic_script': 'indopak',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        const VerseParallels(
          start: (114, 1),
          mushaf: _edition,
          loadSurah: _load,
        ),
        scale: 2,
      ),
    );
    await _settleIndex(tester);
    final arabic = tester.widget<Text>(_displayed((113, 1)));
    expect(arabic.style!.fontFamily, 'Uthmani2');
    expect(arabic.style!.fontSize, greaterThanOrEqualTo(26));
    await _tap(tester, find.text('Test my recall'));
    await _tap(tester, find.bySemanticsLabel('Reveal ayah for 113:1'));
    expect(_displayed((113, 1)), findsOneWidget);
    expect(_displayed((114, 1)), findsNothing);
    tester.view.physicalSize = const Size(568, 320);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Hide'));
    expect(_displayed((113, 1)), findsNothing);
  });

  testWidgets(
    'an unmatched ayah never suggests passages from unrelated examples',
    (tester) async {
      await tester.pumpWidget(
        _app(const VerseParallels(start: (112, 1), loadSurah: _load)),
      );
      await _settleIndex(tester);
      expect(find.textContaining('No close match'), findsOneWidget);
      expect(_displayed((7, 112)), findsNothing);
      expect(_displayed((2, 48)), findsNothing);
    },
  );

  testWidgets(
    'missing or blank matches are recoverable without a partial list',
    (tester) async {
      var loads = 0;
      await tester.pumpWidget(
        _app(
          VerseParallels(
            start: (55, 13),
            loadSurah: (s) async {
              loads++;
              final verses = Map.of(_verses[s]!);
              if (loads == 1) verses.remove(16);
              if (loads == 2) verses[16] = '  ';
              return verses;
            },
          ),
        ),
      );
      await _settleIndex(tester);
      expect(_displayed((55, 13)), findsNothing);
      await _tap(tester, find.textContaining('Try again'));
      expect(_displayed((55, 13)), findsNothing);
      await _tap(tester, find.textContaining('Try again'));
      expect(loads, 3);
      expect(_displayed((55, 13)), findsWidgets);
      expect(find.text('55:13 · 30 matches'), findsOneWidget);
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
    await tester.scrollUntilVisible(find.text('Hide openings'), -120);
    await _tap(tester, find.text('Hide openings'));
    expect(shared, findsNothing);
    expect(_displayed((26, 37)), findsOneWidget);
    expect(_displayed((7, 112)), findsNothing);
  });

  testWidgets(
    'repeated ayahs support independent recall and stay in reach after rotation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          const VerseParallels(
            start: (55, 42),
            mushaf: _edition,
            loadSurah: _load,
          ),
        ),
      );
      await _settleIndex(tester);
      await _tap(tester, find.text('Test my recall'));
      expect(find.text('Show openings'), findsNothing);
      expect(_displayed((55, 42)), findsNothing);
      final selected = find.bySemanticsLabel('Reveal ayah for 55:42');
      await tester.scrollUntilVisible(selected, 320);
      await _tap(tester, selected);
      expect(_displayed((55, 42)), findsOneWidget);
      final last = find.bySemanticsLabel('Reveal ayah for 55:77');
      await tester.scrollUntilVisible(last, 320);
      await _tap(tester, last);
      for (final size in [const Size(844, 390), const Size(390, 844)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(_displayed((55, 77)).hitTestable(), findsOneWidget);
        expect(find.text('Hide').hitTestable(), findsOneWidget);
      }
      final saved = find.bySemanticsLabel('Hide for 55:42');
      await tester.scrollUntilVisible(saved, -320);
      await tester.pumpAndSettle();
      expect(saved, findsOneWidget);
      await tester.scrollUntilVisible(find.text('Show all'), -320);
      await _tap(tester, find.text('Show all'));
      expect(_displayed((55, 42)), findsAtLeastNWidgets(2));
      expect(find.text('Reveal ayah'), findsNothing);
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
