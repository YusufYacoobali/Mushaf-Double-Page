import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/translation/ayah_share.dart';
import 'package:mushaf_two_page/components/translation/translation_ayah_row.dart';
import 'package:mushaf_two_page/components/translation/translation_content.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/app_review.dart';
import 'package:mushaf_two_page/utils/translation_manager.dart';
import 'package:mushaf_two_page/utils/translation_preferences.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  const english = 'Saheeh International';
  const urdu = 'Fateh Jalandhry (Urdu)';
  const preferences = TranslationPreferencesData(
    translations: [english],
    tafseers: [],
    showArabic: true,
    fontSize: 'Medium',
    arabicScript: 'uthmani',
  );
  // 94:5 from the bundled Uthmani database, including the original harakat.
  late final TranslationAyah verse;
  late final Directory temp;
  final calls = <Map<dynamic, dynamic>>[];
  var rejectImages = false;
  var rejectText = false;

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('ayah-share');
    for (final font in {
      'Inter': 'Inter-VariableFont_opsz,wght.ttf',
      'Uthmani2': 'uthmani2.ttf',
      'IndoPak': 'DigitalKhattIndoPak.otf',
      'NotoNaskh': 'NotoNaskhArabic-VariableFont_wght.ttf',
    }.entries) {
      await (FontLoader(
        font.key,
      )..addFont(rootBundle.load('assets/fonts/${font.value}'))).load();
    }
    await TranslationManager.load();
    await TranslationManager.loadSource(urdu);
    verse = TranslationAyah(
      surah: 94,
      ayah: 5,
      arabic: 'فَإِنَّ مَعَ ٱلْعُسْرِ يُسْرًا',
      translations: {english: TranslationManager.getSurah(94)[5]!},
      tafseers: const {'Commentary': 'Excluded from the card'},
    );
  });
  tearDownAll(() => temp.delete(recursive: true));

  setUp(() {
    calls.clear();
    rejectText = false;
    rejectImages = false;
    messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
    messenger.setMockMethodCallHandler(share, (call) async {
      final args = call.arguments as Map;
      calls.add(args);
      if (args.containsKey('paths') ? rejectImages : rejectText) {
        throw PlatformException(code: 'unavailable');
      }
      return ''; // Share sheet dismissed.
    });
  });

  Future<BuildContext> button(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppPalette.blackDark.toThemeData(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: Transform.translate(
              offset: const Offset(8, -10),
              child: const SizedBox.square(
                key: ValueKey('share'),
                dimension: 48,
              ),
            ),
          ),
        ),
      ),
    );
    return t.element(find.byKey(const ValueKey('share')));
  }

  Size pngSize(Map args) {
    expect(args['mimeTypes'], ['image/png']);
    final bytes = File(args['paths'].single as String).readAsBytesSync();
    expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    final data = ByteData.sublistView(bytes);
    return Size(data.getUint32(16).toDouble(), data.getUint32(20).toDouble());
  }

  Future<void> expectFooterLogo(Map args) async {
    final bytes = await File(args['paths'].single as String).readAsBytes();
    final card = await decodeImageFromList(bytes);
    try {
      // The icon is the only emerald artwork on either card. Check the
      // actual PNG left of the app name, allowing for both name widths.
      final pixels = (await card.toByteData())!;
      var emeraldWidth = 0;
      for (var x = 340; x < 460; x++) {
        for (var y = card.height - 153; y < card.height - 79; y++) {
          final i = (y * card.width + x) * 4;
          if (pixels.getUint8(i + 1) > pixels.getUint8(i) + 30) {
            emeraldWidth++;
            break;
          }
        }
      }
      // The green book spans about 60% of the 73px icon, allowing for
      // antialiasing. The old 56px icon had only 34 green columns.
      expect(emeraldWidth, inInclusiveRange(40, 46));
    } finally {
      card.dispose();
    }
  }

  testWidgets('Study menu opens one image share from the ayah button', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TranslationAyahRow(
              item: verse,
              preferences: preferences,
              first: true,
              last: true,
              isFocused: false,
              isBookmarked: false,
              translationsSeen: {verse.reference},
              collapsedTranslations: const {},
              collapsedTafseers: const {},
              onBookmark: null,
              onToggleTranslation: (_) {},
              onToggleTafseer: (_) {},
            ),
          ),
        ),
      ),
    );
    final button = find.byTooltip('Actions for ${verse.reference}');
    final bounds = t.getRect(
      find.byWidgetPredicate((w) => w is PopupMenuButton),
    );
    await t.tap(button);
    await t.pumpAndSettle();
    await t.tap(find.text('Share ayah'));
    await t.pumpAndSettle();
    // The raster thread encodes PNGs in real time outside Flutter's fake clock.
    for (var i = 0; calls.isEmpty && i < 150; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    final args = calls.single;
    expect(args['originWidth'], bounds.width);
    expect(args['originHeight'], bounds.height);
    expect(args['originX'], bounds.left);
    expect(args['originY'], bounds.top);
    expect(pngSize(args), const Size.square(1080));
    await t.runAsync(() => expectFooterLogo(args));
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'PNG includes a reference and one store link, with the visible iPad anchor',
    (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final context = await button(t);
        await t.runAsync(() => shareAyah(context, verse, preferences));
        final args = calls.single;
        expect(args['subject'], 'Quran 94:5 · Ash-Sharh');
        expect(args['text'], '${args['subject']}\n${AppReview.iosAppStoreUrl}');
        expect(args['paths'].single, endsWith('/Quran-94-5.png'));
        expect(pngSize(args), const Size.square(1080));
        await t.runAsync(() => expectFooterLogo(args));
        expect(args['originX'], 350);
        expect(args['originY'], 0);
        expect(args['originWidth'], 40);
        expect(args['originHeight'], 38);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'the full Urdu translation of 2:282 expands the image vertically',
    (t) async {
      final context = await button(t);
      const selected = TranslationPreferencesData(
        translations: [urdu],
        tafseers: [],
        showArabic: false,
        fontSize: 'Large',
        arabicScript: 'indopak',
      );
      final item = TranslationAyah(
        surah: 2,
        ayah: 282,
        arabic: '',
        translations: {
          urdu: TranslationManager.getSurah(2, source: urdu)[282]!,
        },
        tafseers: const {},
      );
      await t.runAsync(() => shareAyah(context, item, selected));
      final size = pngSize(calls.single);
      expect(size.width, 1080);
      expect(size.height, inInclusiveRange(1800, 4096));
      await t.runAsync(() => expectFooterLogo(calls.single));
      expect(
        calls.single['text'],
        'Quran 2:282 · Al-Baqarah\n${AppReview.androidPlayStoreUrl}',
      );
    },
  );

  testWidgets('text fallback keeps the intact citation and excludes tafsir', (
    t,
  ) async {
    rejectImages = true;
    final context = await button(t);
    await t.runAsync(() => shareAyah(context, verse, preferences));
    expect(calls, hasLength(2));
    expect(calls.first['paths'], isNotEmpty);
    expect(calls.last['paths'], isNull);
    final text = calls.last['text'] as String;
    expect(text, contains(verse.arabic));
    expect(text, contains('${verse.translations[english]}\n— $english'));
    expect(text, endsWith(AppReview.androidPlayStoreUrl));
    expect(text, isNot(contains('Commentary')));
  });

  testWidgets('failure of both formats offers copy, without further attempts', (
    t,
  ) async {
    rejectImages = rejectText = true;
    final context = await button(t);
    await t.runAsync(() => shareAyah(context, verse, preferences));
    await t.pumpAndSettle();
    expect(calls, hasLength(2));
    expect(find.textContaining('Copy ayah'), findsOneWidget);
  });

  testWidgets('empty verse never opens a sheet with a link alone', (t) async {
    final context = await button(t);
    const empty = TranslationAyah(
      surah: 1,
      ayah: 1,
      arabic: '',
      translations: {english: ''},
      tafseers: {'Commentary': 'Excluded'},
    );
    await shareAyah(context, empty, preferences);
    await t.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.textContaining('No ayah text'), findsOneWidget);
  });
}
