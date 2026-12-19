import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/bookmark_modal.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/bookmark.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/models/reading_position.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/reader_highlight_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'folded_duo_dock_test.dart' show openReader;

const indo = 'indopak_tajweed', madani = 'madani_1441h_15';

ReadingPosition splitPosition() => ReadingPosition(
  name: 'Revision',
  colour: PositionColour.violet,
  origin: ReadingPosition.anchor(mushaf: indo, page: 60, surah: 2, ayah: 255)!,
);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openSheet(
  WidgetTester tester, {
  String mushaf = indo,
  int page = 6,
  double scale = 1,
  ValueChanged<Bookmark>? onJump,
}) async {
  var positions = await StorageManager.getReadingPositions();
  var bookmarks = await StorageManager.getBookmarks(mushaf);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => BookmarksModal(
              page: Bookmark(pageNumber: page, mushaf: mushaf),
              anchor: ReadingPosition.anchor(mushaf: mushaf, page: page),
              positions: positions,
              bookmarks: bookmarks,
              onChanged: (b, p) {
                bookmarks = b;
                positions = p;
              },
              onJumpToBookmark: onJump ?? (_) {},
            ).show(context),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tap(tester, find.text('Open'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(PageAyahIndex.load);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('use the selected ayah or the first visible ayah, never a cover', () {
    Bookmark? anchor(int page, [int? s, int? a]) =>
        ReadingPosition.anchor(mushaf: indo, page: page, surah: s, ayah: a);
    expect(anchor(1), isNull);
    expect(anchor(6)!.id, '$indo:2:5');
    expect(anchor(6, 1, 1)!.id, '$indo:2:5');
    expect(anchor(6, 2, 10)!.id, '$indo:2:10');
  });

  test(
    'the exact split leaf survives restarts and visiting every edition',
    () async {
      final original = splitPosition();
      await StorageManager.saveReadingPositions([original]);
      await (await SharedPreferences.getInstance()).reload();
      final position = (await StorageManager.getReadingPositions()).single;
      expect(position.id, original.id);
      expect(position.colour, PositionColour.violet);
      expect(position.name, 'Revision');
      for (final edition in MushafEdition.all) {
        final location = position.resolve(edition.id);
        expect(location.id, '${edition.id}:2:255');
        expect(
          PageAyahIndex.ayahsForPage(location.pageNumber, mushaf: edition.id),
          contains((surah: 2, ayah: 255)),
          reason: edition.id,
        );
      }
      expect(position.resolve(madani).pageNumber, 45);
      expect(position.resolve(indo).pageNumber, 60);
    },
  );

  test(
    'independent positions at the same ayah coexist with unreadable rows',
    () async {
      final marks = List.generate(12, (_) => splitPosition());
      SharedPreferences.setMockInitialValues({
        'reading_positions_v1': <String>[
          'broken',
          jsonEncode({...marks.first.toMap(), 'ayah': 999}),
        ],
      });
      await StorageManager.saveReadingPositions(marks);
      expect(
        (await StorageManager.getReadingPositions()).map((p) => p.id).toSet(),
        hasLength(12),
      );
      await StorageManager.saveReadingPositions([]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('reading_positions_v1'), hasLength(2));
      expect(await StorageManager.getReadingPositions(), isEmpty);
    },
  );

  test(
    'naming legacy bookmarks keeps identity and leaves other editions intact',
    () async {
      const other =
          '{"mushaf":"madani_1441h_15","pageNumber":8,"name":"Other"}';
      SharedPreferences.setMockInitialValues({
        'bookmarks1': <String>[
          '{"pageNumber":6}',
          '{"pageNumber":6,"surahNumber":2,"ayah":10}',
          other,
          'broken',
        ],
      });
      final marks = await StorageManager.getBookmarks(indo);
      expect(marks, hasLength(2));
      await StorageManager.saveBookmarks([
        for (final mark in marks) mark.renamed('  Friday  '),
      ]);
      final restored = await StorageManager.getBookmarks(indo);
      expect(
        restored.map((b) => b.id),
        unorderedEquals(['$indo:p6', '$indo:2:10']),
      );
      expect(restored.map((b) => b.name), everyElement('Friday'));
      expect(restored.first.renamed('  ').toMap(), isNot(contains('name')));
      expect(
        (await SharedPreferences.getInstance()).getStringList('bookmarks1'),
        containsAll([other, 'broken']),
      );
    },
  );

  testWidgets(
    'quick move is explicit, reversible and leaves other places intact',
    (t) async {
      final original = splitPosition();
      final other = ReadingPosition(
        name: 'Daily',
        colour: PositionColour.teal,
        origin: original.origin,
      );
      await StorageManager.saveReadingPositions([original, other]);
      await openSheet(t, mushaf: madani);
      await tap(t, find.byTooltip('Move Revision here'));
      expect(find.text('Move position?'), findsOneWidget);
      expect(find.text('Al-Baqarah · 2:255 · p. 42'), findsWidgets);
      await tap(t, find.text('Cancel'));
      expect(
        (await StorageManager.getReadingPositions()).first.origin.pageNumber,
        60,
      );
      await tap(t, find.byTooltip('Move Revision here'));
      await tap(t, find.text('Move and save'));
      var saved = await StorageManager.getReadingPositions();
      expect(saved.first.id, original.id);
      expect(saved.first.origin.mushaf, madani);
      expect(saved.first.origin.pageNumber, 6);
      expect(saved.last.origin.pageNumber, 60);
      expect(find.byTooltip('Move Revision here'), findsNothing);
      await tap(t, find.text('Undo move'));
      saved = await StorageManager.getReadingPositions();
      expect(saved.first.origin.mushaf, indo);
      expect(saved.first.origin.pageNumber, 60);
      expect(saved.first.id, original.id);
      expect(saved.last.id, other.id);
    },
  );

  testWidgets(
    'move and undo remain reachable with large text in a narrow sheet',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      await StorageManager.saveReadingPositions([splitPosition()]);
      await openSheet(t, mushaf: madani, scale: 2);
      await tap(t, find.byTooltip('Move Revision here'));
      await tap(t, find.text('Move and save'));
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      await tap(t, find.text('Undo move'));
      expect(
        (await StorageManager.getReadingPositions()).single.origin.pageNumber,
        60,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'deletion stays inside the editor and Cancel preserves the draft',
    (t) async {
      await StorageManager.saveReadingPositions([splitPosition()]);
      await openSheet(t, mushaf: madani);
      await tap(t, find.byTooltip('Edit Revision'));
      await t.enterText(find.byType(TextField), 'Evening');
      await tap(t, find.byTooltip('Delete position'));
      expect(find.text('Delete position?'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Al-Baqarah · 2:255 · p. 42'), findsWidgets);
      await tap(t, find.text('Cancel'));
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Evening',
      );
      await tap(t, find.byTooltip('Cancel'));
      expect(
        (await StorageManager.getReadingPositions()).single.name,
        'Revision',
      );
    },
  );

  testWidgets(
    'empty Saved can bookmark the exact anchor with one explicit tap',
    (t) async {
      await openSheet(t);
      await tap(t, find.text('Save 2:5'));
      final mark = (await StorageManager.getBookmarks(indo)).single;
      expect(mark.ayah, 5);
      expect(mark.surahNumber, 2);
      expect(mark.pageNumber, 6);
      expect(await StorageManager.getReadingPositions(), isEmpty);
    },
  );

  testWidgets(
    'rename and recolour keep the original leaf until an explicit move',
    (t) async {
      final position = splitPosition();
      await StorageManager.saveReadingPositions([position]);
      await openSheet(t, mushaf: madani);
      await t.longPress(find.text('Revision'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '  Evening  ');
      await tap(t, find.byTooltip('Blue'));
      await tap(t, find.text('Save changes'));
      final renamed = (await StorageManager.getReadingPositions()).single;
      expect(renamed.id, position.id);
      expect(renamed.origin.pageNumber, 60);
      expect(renamed.origin.mushaf, indo);
      expect(renamed.name, 'Evening');
      expect(renamed.colour, PositionColour.blue);
      await tap(t, find.byTooltip('Edit Evening'));
      await tap(t, find.text('Move to current place'));
      await tap(t, find.byTooltip('Cancel'));
      expect(
        (await StorageManager.getReadingPositions()).single.origin.pageNumber,
        60,
      );
      await tap(t, find.byTooltip('Edit Evening'));
      await tap(t, find.text('Move to current place'));
      await tap(t, find.text('Move and save'));
      final moved = (await StorageManager.getReadingPositions()).single;
      expect(moved.id, position.id);
      expect(
        moved.origin.id,
        ReadingPosition.anchor(mushaf: madani, page: 6)!.id,
      );
      await tap(t, find.byTooltip('Edit Evening'));
      await tap(t, find.byTooltip('Delete position'));
      await tap(t, find.text('Delete'));
      expect(await StorageManager.getReadingPositions(), isEmpty);
    },
  );

  testWidgets(
    'page and exact ayah can be saved together, edited and reopened',
    (t) async {
      addTearDown(t.view.reset);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      Bookmark? jump;
      await openSheet(t, onJump: (b) => jump = b);
      await tap(t, find.text('Save page'));
      await tap(t, find.text('Save 2:5'));
      expect(find.text('Save 2:5'), findsNothing);
      expect(
        (await StorageManager.getBookmarks(indo)).map((b) => b.id),
        unorderedEquals(['$indo:p6', '$indo:2:5']),
      );
      await tap(t, find.byTooltip('Edit saved page'));
      await t.enterText(find.byType(TextField), 'Class notes');
      await tap(t, find.byTooltip('Delete bookmark'));
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Class notes',
      );
      await tap(t, find.text('Save changes'));
      await tap(t, find.byTooltip('Close bookmarks'));
      await tap(t, find.text('Open'));
      expect(find.text('Class notes'), findsOneWidget);
      await tap(t, find.text('2:5'));
      expect(jump!.id, '$indo:2:5');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Clear a position draft to see suggestions again after rotation',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await openSheet(t);
      await tap(t, find.text('New'));
      await tap(t, find.text('Revision'));
      expect(find.byType(ActionChip), findsNothing);
      await tap(t, find.byTooltip('Blue'));
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Revision',
      );
      expect(find.text('Blue'), findsOneWidget);
      await tap(t, find.byTooltip('Clear name'));
      await tap(t, find.text('Hifdh'));
      await tap(t, find.text('Save position'));
      final position = (await StorageManager.getReadingPositions()).single;
      expect(position.name, 'Hifdh');
      expect(position.colour, PositionColour.blue);
    },
  );

  testWidgets('New suggests unused names and colours', (t) async {
    await openSheet(t);
    await tap(t, find.text('New'));
    await tap(t, find.text('Daily reading'));
    await tap(t, find.text('Save position'));
    await tap(t, find.text('New'));
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Daily reading'),
      ),
      findsNothing,
    );
    await tap(t, find.text('Revision'));
    await tap(t, find.text('Save position'));
    final marks = await StorageManager.getReadingPositions();
    expect(marks, hasLength(2));
    expect(marks.first.colour, isNot(marks.last.colour));
  });

  testWidgets('save a named page, reopen it and remove it independently', (
    t,
  ) async {
    Bookmark? jump;
    await openSheet(t, onJump: (b) => jump = b);
    await tap(t, find.text('Save page'));
    await t.longPress(find.text('Page bookmark'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Friday');
    await tap(t, find.text('Save changes'));
    expect((await StorageManager.getBookmarks(indo)).single.name, 'Friday');
    await tap(t, find.text('Friday'));
    expect(jump!.id, '$indo:p6');
    await tap(t, find.text('Open'));
    await tap(t, find.byTooltip('Edit Friday'));
    await tap(t, find.byTooltip('Delete bookmark'));
    await tap(t, find.text('Delete'));
    expect(await StorageManager.getBookmarks(indo), isEmpty);
  });

  testWidgets(
    'compact screen and landscape keyboard keep position editing scrollable',
    (t) async {
      addTearDown(t.view.reset);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      await openSheet(t, scale: 1.5);
      await tap(t, find.text('New'));
      await t.enterText(find.byType(TextField), '    ');
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save position'),
            )
            .onPressed,
        isNull,
      );
      await tap(t, find.text('Revision'));
      t.view.physicalSize = const Size(568, 320);
      t.view.viewInsets = const FakeViewPadding(bottom: 155);
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Gold'));
      await tap(t, find.text('Save position'));
      final mark = (await StorageManager.getReadingPositions()).single;
      expect(mark.colour, PositionColour.gold);
      expect(mark.origin.ayah, 5);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'save a tapped ayah, swipe away, then reopen the exact highlight',
    (t) async {
      final events = await openReader(t, false);
      events.success({
        'width': 390,
        'height': 844,
        'closed': false,
        'divisions': [],
      });
      t.view.physicalSize = const Size(390, 844);
      t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 12));
      await t.pumpAndSettle();
      final r = t.getRect(find.byKey(const ValueKey('quran-page-4')));
      final hit = AyahRectIndex.rectsFor(4, 1, 3).first.center;
      await t.tapAt(r.topLeft + Offset(hit.dx * r.width, hit.dy * r.height));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Bookmarks'));
      await tap(t, find.text('New'));
      await tap(t, find.text('Hifdh'));
      await tap(t, find.text('Save position'));
      expect(
        (await StorageManager.getReadingPositions()).single.origin.id,
        '$indo:1:3',
      );
      await tap(t, find.byTooltip('Close bookmarks'));
      await t.dragFrom(const Offset(20, 310), const Offset(312, 0));
      await t.pumpAndSettle();
      expect(await ReaderHighlightPreferences.load(indo), isNull);
      await tap(t, find.byTooltip('Bookmarks'));
      await tap(t, find.text('Hifdh'));
      expect(
        (await ReaderHighlightPreferences.load(indo))?.identity,
        '$indo:4:1:3',
      );
      expect(find.byKey(const ValueKey('quran-page-4')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
