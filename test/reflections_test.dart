import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/reflections/reflection_store.dart';
import 'package:mushaf_two_page/reflections/reflections_page.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:sqflite/sqflite.dart';

// Keep the real sqflite query builder and row decoder. Stub only platform I/O.
class _JournalDb {
  final rows = <(int, int), List>{};
  bool failRead = false, failWrite = false;
  Future<Object?> handle(MethodCall call) async {
    final sql = call.arguments['sql'] as String? ?? '';
    final args = call.arguments['arguments'] as List? ?? [];
    (int, int) key() => (args[0] as int, args[1] as int);

    switch (call.method) {
      case 'openDatabase':
        return {'id': 1};
      case 'execute':
        return null;
      case 'query':
        if (sql == 'PRAGMA user_version') {
          return {
            'columns': ['user_version'],
            'rows': [
              [0],
            ],
          };
        }
        if (failRead) throw PlatformException(code: 'unavailable');
        return {
          'columns': ['surah', 'ayah', 'body', 'updated'],
          'rows': args.isEmpty ? rows.values.toList() : [?rows[key()]],
        };
      case 'insert':
        expect(sql, contains('INSERT OR REPLACE INTO reflections'));
        if (failWrite) throw PlatformException(code: 'full');
        rows[key()] = args;
        return 1;
      case 'update':
        expect(
          sql,
          contains('DELETE FROM reflections WHERE surah = ? AND ayah = ?'),
        );
        return rows.remove(key()) == null ? 0 : 1;
      default:
        throw UnsupportedError(call.method);
    }
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const sqlite = MethodChannel('com.tekartik.sqflite');
  final messenger = binding.defaultBinaryMessenger;
  late _JournalDb db;
  databaseFactory = databaseFactorySqflitePlugin;

  setUp(() {
    db = _JournalDb();
    messenger.setMockMethodCallHandler(paths, (_) async => '/app/support');
    messenger.setMockMethodCallHandler(sqlite, db.handle);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(sqlite, null);
  });

  test(
    'validates ayahs and preserves other entries across updates and deletion',
    () async {
      for (final (s, a) in [(0, 1), (1, 0), (1, 8), (114, 7), (115, 1)]) {
        await expectLater(
          ReflectionStore.save(s, a, 'test'),
          throwsArgumentError,
        );
      }
      await expectLater(ReflectionStore.save(1, 1, '  '), throwsArgumentError);
      await ReflectionStore.save(1, 7, 'Original');
      await ReflectionStore.save(114, 6, 'Last verse');
      await ReflectionStore.save(
        1,
        7,
        "A reader’s thought\nwith 'quotes' and ✨",
      );
      expect((await ReflectionStore.all()).length, 2);
      expect(
        (await ReflectionStore.get(1, 7))!.body,
        "A reader’s thought\nwith 'quotes' and ✨",
      );
      await ReflectionStore.delete(1, 7);
      expect(await ReflectionStore.get(1, 7), isNull);
      expect((await ReflectionStore.all()).single.reference, '114:6');
    },
  );

  test(
    'search recognises marked Arabic, names and exact verse numbers',
    () async {
      await ReflectionStore.save(2, 25, 'first');
      await ReflectionStore.save(2, 255, 'مُلاحَظَة');
      await ReflectionStore.save(1, 1, 'Other');
      final entries = await ReflectionStore.all();
      for (final query in ['٢ : ٢٥٥', '02:255', '۲:۲۵۵', 'ملاحظة']) {
        expect(Reflection.search(entries, query).single.reference, '2:255');
      }
      expect(Reflection.search(entries, '2:25').single.body, 'first');
      expect(Reflection.search(entries, '2:2'), isEmpty);
      expect(Reflection.search(entries, 'AL BAQARAH').length, 2);
      expect(Reflection.search(entries, ' cow ').length, 2);
      expect(Reflection.search(entries, 'opening').single.body, 'Other');
    },
  );

  (int, int)? opened;

  Future<void> launch(WidgetTester tester, {bool large = false}) async {
    opened = null;
    await tester.pumpWidget(
      MaterialApp(
        theme: (large ? AppPalette.blackDark : AppPalette.emerald)
            .toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => editReflection(
                    context,
                    mushaf: 'indopak_tajweed',
                    surah: 2,
                    ayah: 255,
                  ),
                  child: const Text('Study'),
                ),
                TextButton(
                  onPressed: () async {
                    opened = await Navigator.push<(int, int)>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ReflectionsPage(
                          mushaf: 'madani',
                          surah: 2,
                          ayah: 255,
                        ),
                      ),
                    );
                  },
                  child: const Text('Journal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'writes from Study and reopens from another edition, searches and returns verse',
    (tester) async {
      await launch(tester);
      await tap(tester, find.text('Study'));
      expect(find.text('Al-Baqarah · 2:255'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'Personal note');
      await tester.pump();
      await tap(tester, find.text('Save'));
      expect(find.text('Reflection saved for 2:255'), findsOneWidget);
      await tap(tester, find.text('Journal'));
      expect(find.text('Personal note'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'elsewhere');
      await tester.pumpAndSettle();
      expect(find.text('No matching reflections'), findsOneWidget);
      await tap(tester, find.byTooltip('Clear search'));
      await tap(tester, find.text('Edit reflection'));
      await tester.enterText(find.byType(TextField), 'Updated');
      await tester.pump();
      await tap(tester, find.text('Save'));
      expect(find.text('Updated'), findsOneWidget);
      await tap(tester, find.text('Open 2:255'));
      expect(opened, (2, 255));
    },
  );

  testWidgets(
    'a matched sentence stays visible and editing preserves the filter',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await ReflectionStore.save(
        2,
        255,
        '${'A long paragraph. ' * 20}A thought for my family.',
      );
      await launch(tester);
      await tap(tester, find.text('Journal'));
      await tester.enterText(find.byType(TextField), 'family');
      await tester.pumpAndSettle();
      expect(find.textContaining('… '), findsOneWidget);
      expect(find.text('Edit reflection'), findsNothing);
      await tap(tester, find.byTooltip('Edit reflection on 2:255'));
      await tester.enterText(find.byType(TextField), 'Share with family');
      await tester.pump();
      await tap(tester, find.text('Save'));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'family',
      );
      expect(find.text('Share with family'), findsOneWidget);
      await tap(tester, find.byTooltip('How notes are stored'));
      expect(find.textContaining('Device backups'), findsOneWidget);
    },
  );

  testWidgets(
    'resizing keeps a reflection draft, caret and independent verse order',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await ReflectionStore.save(2, 255, 'A later ayah');
      await ReflectionStore.save(1, 2, 'An earlier ayah');
      await launch(tester);
      await tap(tester, find.text('Journal'));
      await tap(tester, find.text('Recent'));
      expect(
        tester.getTopLeft(find.text('An earlier ayah')).dy,
        lessThan(tester.getTopLeft(find.text('A later ayah')).dy),
      );
      await tap(tester, find.text('Edit reflection'));
      await tester.enterText(find.byType(TextField), 'In progress');
      tester.widget<TextField>(find.byType(TextField)).controller!.selection =
          const TextSelection.collapsed(offset: 3);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      expect(controller.text, 'In progress');
      expect(controller.selection.baseOffset, 3);
      expect(tester.getTopLeft(find.byType(TextField)).dx, greaterThan(400));
      await tap(tester, find.text('Save'));
      expect((await ReflectionStore.get(2, 255))!.body, 'In progress');
      expect((await ReflectionStore.get(1, 2))!.body, 'An earlier ayah');
    },
  );

  testWidgets('dirty drafts and deletion each need explicit confirmation', (
    tester,
  ) async {
    await launch(tester);
    await tap(tester, find.text('Journal'));
    await tap(tester, find.text('New reflection'));
    await tester.enterText(find.byType(TextField), 'Draft');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Keep writing'));
    expect(find.text('Draft'), findsOneWidget);
    await tap(tester, find.text('Save'));
    await tap(tester, find.byTooltip('Edit reflection on 2:255'));
    await tap(tester, find.byTooltip('Delete reflection'));
    await tap(tester, find.text('Cancel'));
    expect(db.rows.length, 1);
    await tap(tester, find.byTooltip('Delete reflection'));
    await tap(tester, find.text('Delete'));
    expect(db.rows, isEmpty);
    expect(find.text('New reflection'), findsOneWidget);
  });

  testWidgets(
    'read failure blocks editing and write failure keeps draft for retry',
    (tester) async {
      await launch(tester);
      db.failRead = true;
      await tap(tester, find.text('Study'));
      expect(find.byType(TextField), findsNothing);
      db.failRead = false;
      await tap(tester, find.text('Try again'));
      await tester.enterText(find.byType(TextField), 'Keep this');
      await tester.pump();
      db.failWrite = true;
      await tap(tester, find.text('Save'));
      expect(find.text('Keep this'), findsOneWidget);
      expect(db.rows, isEmpty);
      db.failWrite = false;
      await tap(tester, find.text('Save'));
      expect(db.rows.values.single[2], 'Keep this');
    },
  );

  testWidgets('large type, RTL input and a small screen with keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await ReflectionStore.save(1, 7, 'Another note');
    await ReflectionStore.save(3, 1, 'A third note');
    await launch(tester, large: true);
    await tap(tester, find.text('Journal'));
    await tap(tester, find.text('Recent'));
    expect(find.text('Quran order'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 650));
    await tester.pumpAndSettle();
    await tap(tester, find.text('New reflection'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.enterText(find.byType(TextField), '٢٥٥. ملاحظة');
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).textDirection,
      TextDirection.rtl,
    );
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Save'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Open 2:255'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Open 2:255'));
    expect(opened, (2, 255));
  });

  test('highlighting preserves Arabic marks, punctuation, and emoji', () async {
    const original = 'First ✨ مُلاحَظَة ١٢. A reminder.';
    await ReflectionStore.save(3, 8, original);
    final entry = (await ReflectionStore.all()).single;
    final excerpt = entry.excerpt('ملاحظة 12');
    expect(excerpt.match, 'مُلاحَظَة ١٢.');
    expect(excerpt.before + excerpt.match + excerpt.after, original);
    expect(entry.excerpt('3:8').match, isEmpty);
    await ReflectionStore.save(3, 8, '${'a\n' * 9}Last line');
    expect((await ReflectionStore.get(3, 8))!.excerpt('last').before, '… ');
  });

  testWidgets(
    'an active search survives rotation and clears after deleting the last result',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await ReflectionStore.save(2, 255, 'One short phrase to remember.');
      await launch(t);
      await tap(t, find.text('Journal'));
      await t.enterText(find.byType(TextField), 'phrase');
      await t.pumpAndSettle();
      final note = find.text('One short phrase to remember.');
      final span = t.widget<Text>(note).textSpan! as TextSpan;
      expect((span.children!.first as TextSpan).text, 'phrase');
      for (final size in [const Size(844, 390), const Size(390, 844)]) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        expect(find.text('phrase'), findsOneWidget);
        expect(find.text('Al-Baqarah · 2:255'), findsNWidgets(2));
        expect(
          t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
          isTrue,
        );
      }
      await tap(t, find.byTooltip('Edit reflection on 2:255'));
      await tap(t, find.byTooltip('Delete reflection'));
      await tap(t, find.text('Delete'));
      expect(find.byType(TextField), findsNothing);
      await tap(t, find.text('New reflection'));
      await t.enterText(find.byType(TextField), 'Fresh note');
      await t.pump();
      await tap(t, find.text('Save'));
      expect(find.text('Fresh note'), findsOneWidget);
      expect(find.text('No matching reflections'), findsNothing);
    },
  );
}
