import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/translation/lesson_bar.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const id = 'indopak_classic_11';
  const start = (verse: (2, 282), mushaf: id, page: 101);
  setUpAll(PageAyahIndex.load);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'lesson preserves distinct references in teaching order and only copies references',
    () async {
      const last = (verse: (114, 6), mushaf: id, page: 1213);
      const first = (verse: (1, 1), mushaf: id, page: 10);
      final list = const LessonList(
        [],
      ).toggle(last).toggle(start).toggle(first);
      final pending = list.save();
      final read = LessonList.load();
      expect(await pending, isTrue);
      final saved = await read;
      expect(saved.stops, [last, start, first]);
      expect(
        saved.references(id),
        matches(RegExp(r'114:6[\s\S]+2:282[\s\S]+1:1')),
      );
      expect(saved.references(id), isNot(contains(id)));
      expect(saved.toggle((verse: (2, 282), mushaf: id, page: 102)).stops, [
        last,
        first,
      ]);
      expect((await SharedPreferences.getInstance()).getKeys(), {
        LessonList.key,
      });
    },
  );

  test(
    'malformed references never open the wrong ayah or replace the existing list',
    () async {
      for (final row in [
        '1:8:10:$id',
        '115:1:10:$id',
        '-1:1:2:$id',
        '2:3:4',
        '2:9:not-a-page:$id',
      ]) {
        SharedPreferences.setMockInitialValues({
          LessonList.key: <String>[row],
        });
        await expectLater(LessonList.load(), throwsFormatException);
        expect(
          (await SharedPreferences.getInstance()).getStringList(LessonList.key),
          [row],
        );
      }
    },
  );

  testWidgets(
    'unreadable lesson recovery requires confirmation and leaves bookmarks intact',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(568, 280);
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({
        LessonList.key: <String>['2:987:4:$id'],
        'bookmarks': 'unchanged',
      });
      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: LessonBar(
              here: start,
              onOpen: (_) => fail('No jump requested'),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final action in ['Cancel', 'Start again']) {
        await t.tap(find.byTooltip('Reset unreadable list'));
        await t.pumpAndSettle();
        await t.ensureVisible(find.text(action));
        await t.pumpAndSettle();
        await t.tap(find.text(action));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (action == 'Cancel') {
          await expectLater(LessonList.load(), throwsFormatException);
        }
      }
      expect((await LessonList.load()).stops, isEmpty);
      expect(
        (await SharedPreferences.getInstance()).getString('bookmarks'),
        'unchanged',
      );
      expect(find.byTooltip('Keep 2:282 in lesson'), findsOneWidget);
    },
  );

  testWidgets(
    'a second teacher page uses the same edition, even after cancelling a change',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      var here = start;
      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, update) => LessonBar(
                here: here,
                onOpen: (stop) => update(() => here = stop),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      final jump = find.byTooltip('Go to ayah or page');
      final field = find.byKey(const ValueKey('go-to-page'));
      await tap(jump);
      await tap(find.text('Page'));
      await tap(find.byTooltip('Page in another edition'));
      await tap(find.byKey(const ValueKey('edition-madani')));
      await t.enterText(field, '48');
      await t.pumpAndSettle();
      await tap(find.byKey(const ValueKey('jump-leaf-102')));
      await tap(find.text('Go'));
      expect(here, (verse: (2, 282), page: 102, mushaf: id));
      await tap(jump);
      expect(t.widget<TextField>(field).controller!.text, '48');
      expect(find.text('Open 2:282 · p. 94'), findsOneWidget);
      await tap(find.text('Ayah'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(jump);
      expect(t.widget<TextField>(field).controller!.text, '48');
      await t.enterText(field, '49');
      await t.pumpAndSettle();
      await tap(find.text('Go'));
      expect(here.verse, (2, 283));
      expect((await LessonList.load()).stops, isEmpty);
    },
  );

  testWidgets(
    'a student can jump, keep, rotate, copy, revisit a split verse and confirm a new list',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      String? copied;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = call.arguments['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      var here = start;
      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => LessonBar(
                here: here,
                onOpen: (stop) => update(() => here = stop),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      await tap(find.byTooltip('Keep 2:282 in lesson'));
      await tap(find.byTooltip('Go to ayah or page'));
      await t.enterText(find.byKey(const ValueKey('go-to-ayah')), '٢:٢٥٥');
      await t.pumpAndSettle();
      await tap(find.text('Go'));
      expect(here.verse, (2, 255));
      expect((await LessonList.load()).stops, [start]);
      await tap(find.byTooltip('Keep 2:255 in lesson'));
      await tap(find.byTooltip('Lesson passages'));
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      await tap(find.text('Copy references'));
      expect(copied, contains('2:282'));
      expect(copied, contains('2:255'));
      await tap(find.byTooltip('Remove 2:282 from list'));
      expect(find.text('List · 1'), findsOneWidget);
      expect((await LessonList.load()).stops.single.verse, (2, 255));
      await tap(find.text('Copy references'));
      expect(copied, isNot(contains('2:282')));
      expect(copied, contains('1. Al-Baqarah 2:255'));
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      await tap(find.text('Undo'));
      expect(find.text('List · 2'), findsOneWidget);
      final restored = (await LessonList.load()).stops;
      expect(restored.first, start);
      expect(restored.last.verse, (2, 255));
      await tap(find.textContaining('2:282'));
      expect(here, start);
      t.view.physicalSize = const Size(320, 568);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      await tap(find.byTooltip('Lesson passages'));
      await tap(find.text('Clear list'));
      await tap(find.text('Cancel'));
      expect((await LessonList.load()).stops, hasLength(2));
      await tap(find.byTooltip('Remove 2:255 from list'));
      await tap(find.byTooltip('Remove 2:282 from list'));
      expect((await LessonList.load()).stops, isEmpty);
      await tap(find.text('Undo'));
      expect((await LessonList.load()).stops, [start]);
      await tap(find.text('Clear list'));
      await tap(find.widgetWithText(TextButton, 'Clear list').last);
      expect((await LessonList.load()).stops, isEmpty);
    },
  );
}
