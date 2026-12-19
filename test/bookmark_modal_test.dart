import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/bookmark_modal.dart';
import 'package:mushaf_two_page/models/bookmark.dart';
import 'package:mushaf_two_page/utils/recent_surah_history.dart';

void main() {
  for (final portrait in [true, false]) {
    testWidgets(
      'last surah shortcut returns to its saved page portrait=$portrait',
      (tester) async {
        tester.view.physicalSize = portrait
            ? const Size(390, 844)
            : const Size(844, 390);
        tester.view.devicePixelRatio = 1;
        final safe = portrait
            ? const FakeViewPadding(top: 47, bottom: 34)
            : const FakeViewPadding(left: 59, right: 59, bottom: 21);
        tester.view.padding = safe;
        tester.view.viewPadding = safe;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        SurahVisit? visited;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => BookmarksModal(
                    bookmarks: [],
                    positions: [],
                    page: Bookmark(pageNumber: 4, mushaf: 'indopak_tajweed'),
                    anchor: null,
                    onChanged: (_, _) {},
                    onJumpToBookmark: (_) {},
                    previousSurah: const SurahVisit(surah: 2, page: 26),
                    onJumpToPreviousSurah: (visit) => visited = visit,
                  ).show(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final shortcut = find.text('Last surah · Al-Baqarah');
        expect(shortcut, findsOneWidget);
        final rect = tester.getRect(shortcut);
        expect(rect.left, greaterThanOrEqualTo(safe.left));
        expect(
          rect.right,
          lessThanOrEqualTo(tester.view.physicalSize.width - safe.right),
        );
        expect(find.text('p. 23'), findsOneWidget);
        await tester.tap(shortcut);
        await tester.pumpAndSettle();
        expect(visited!.surah, 2);
        expect(visited!.page, 26);
        expect(find.text('Bookmarks'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Change bookmark order without changing storage or the jump target',
    (t) async {
      final marks = [
        Bookmark(pageNumber: 20, mushaf: 'madani', name: 'Zayd'),
        Bookmark(pageNumber: 33, mushaf: 'madani', name: 'Aisha'),
        Bookmark(pageNumber: 12, mushaf: 'madani', name: 'Noor'),
      ];
      Bookmark? opened;
      await t.pumpWidget(const MaterialApp(home: Scaffold()));
      BookmarksModal(
        bookmarks: marks,
        positions: const [],
        page: marks.last,
        anchor: null,
        onChanged: (_, _) => fail('Sorting must not rewrite bookmarks'),
        onJumpToBookmark: (b) => opened = b,
      ).show(t.element(find.byType(Scaffold)));
      await t.pumpAndSettle();
      Future<void> tap(Finder item) async {
        await t.tap(item);
        await t.pumpAndSettle();
      }

      Future<void> selectOrder(String label) async {
        await tap(find.byTooltip('Organise bookmarks'));
        await tap(
          find.ancestor(
            of: find.text(label),
            matching: find.bySubtype<PopupMenuItem<dynamic>>(),
          ),
        );
      }

      double y(String label) => t.getCenter(find.text(label)).dy;
      expect(y('Noor'), lessThan(y('Zayd')));
      expect(y('Zayd'), lessThan(y('Aisha')));
      await selectOrder('Name');
      expect(y('Aisha'), lessThan(y('Noor')));
      await selectOrder('Newest first');
      expect(y('Noor'), lessThan(y('Aisha')));
      expect(y('Aisha'), lessThan(y('Zayd')));
      expect(marks.first.name, 'Zayd');
      await tap(find.text('Aisha'));
      expect(opened, same(marks[1]));
    },
  );

  testWidgets('A saved page can be edited immediately at large text sizes', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    final saved = Bookmark(
      pageNumber: 20,
      mushaf: 'madani',
      name: 'Friday reading',
    );
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: const Scaffold(),
      ),
    );
    BookmarksModal(
      bookmarks: [saved],
      positions: const [],
      page: Bookmark(pageNumber: 20, mushaf: 'madani'),
      anchor: null,
      onChanged: (_, _) => fail('Cancel must not rewrite bookmarks'),
      onJumpToBookmark: (_) => fail('Editing must not navigate'),
    ).show(t.element(find.byType(Scaffold)));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Edit saved page'));
    await t.pumpAndSettle();
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'Friday reading',
    );
    t.view.physicalSize = const Size(568, 320);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Cancel'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
