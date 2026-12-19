import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/pages/mushaf_picker.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/mushaf_files.dart';

// Real filesystem futures need an event-loop turn between fake-async frames.
Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
  await tester.pumpAndSettle();
  expect(finder, findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(PageAyahIndex.load);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Settings opens the catalogue and previews without downloading', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: const Settings(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MushafPicker), findsNothing);
    await tester.tap(find.text('Pick Mushaf'));
    await tester.pumpAndSettle();
    expect(find.byType(MushafPicker), findsOneWidget);
    expect(find.text('In use'), findsOneWidget);
    expect(find.text('Recommended'), findsNWidgets(2));
    for (final id in ['indopak_tajweed', 'madani_1441h_15']) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('mushaf-$id')),
          matching: find.text('Recommended'),
        ),
        findsOneWidget,
      );
    }
    await tester.tap(find.text('Madani'));
    await tester.pumpAndSettle();
    expect(find.text('Recommended'), findsOneWidget);
    expect(find.text('In use'), findsNothing);
    expect(find.text('Madani 1441H'), findsOneWidget);
    expect(find.text('Madani Classic'), findsNothing);
    await tester.tap(find.text('Indo-Pak'));
    await tester.pumpAndSettle();
    expect(find.text('Madani 1441H'), findsNothing);
    expect(find.text('Recommended'), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mushaf-indopak_classic_11')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('Download and use · 235 MB'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await StorageManager.getMushaf(), 'indopak_tajweed');

    for (final edition
        in MushafEdition.all
            .where((e) => e.recommended)
            .followedBy(
              MushafEdition.all.where((e) => !e.legacy && !e.recommended),
            )) {
      final card = find.byKey(ValueKey('mushaf-${edition.id}'));
      await tester.scrollUntilVisible(
        card,
        190,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.descendant(of: card, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text(edition.name)),
        findsOneWidget,
      );
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sample zoom supports panning, reset and rotation without switching editions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.blackDark.toThemeData(),
          home: const MushafPicker(selected: 'indopak_tajweed'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mushaf-madani_1441h_15')));
      await tester.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      final zoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      Future<void> tapZoom(String label) async {
        final button = find.byTooltip(label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      final center = tester.getSize(viewer).center(Offset.zero);
      expect(zoom.value.isIdentity(), isTrue);
      await tapZoom('Zoom sample');
      expect(zoom.value.getMaxScaleOnAxis(), 2);
      expect(zoom.toScene(center), center);
      await tester.timedDrag(
        viewer,
        const Offset(60, 0),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      expect(zoom.toScene(center).dx, lessThan(center.dx));
      await tapZoom('Reset sample zoom');
      expect(zoom.value.isIdentity(), isTrue);
      await tapZoom('Zoom sample');
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(zoom.value.isIdentity(), isTrue);

      await tapZoom('Zoom sample');
      final size = tester.getSize(viewer);
      final page = MushafEdition.of('madani_1441h_15');
      // Landscape zoom should fill the dialog width. Large drags should
      // stay within the page instead of revealing empty space on the sides.
      expect(
        zoom.value.getMaxScaleOnAxis() * size.height * page.aspectRatio,
        closeTo(size.width, .01),
      );
      await tester.timedDrag(
        viewer,
        const Offset(160, 0),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      final middle = size.center(Offset.zero);
      expect(zoom.toScene(middle).dx, closeTo(middle.dx, .01));
      await tester.timedDrag(
        viewer,
        const Offset(0, -70),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      expect(zoom.toScene(middle).dy, greaterThan(middle.dy + 1));
      await tapZoom('Reset sample zoom');
      expect(zoom.value.isIdentity(), isTrue);

      final point = tester.getCenter(viewer);
      final first = await tester.startGesture(point - const Offset(30, 0));
      final second = await tester.startGesture(point + const Offset(30, 0));
      await tester.pump();
      await first.moveBy(const Offset(-24, 0));
      await second.moveBy(const Offset(24, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await first.moveBy(const Offset(-24, 0));
      await second.moveBy(const Offset(24, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await first.up();
      await second.up();
      await tester.pumpAndSettle();
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1.1));
      await tapZoom('Reset sample zoom');
      expect(zoom.value.isIdentity(), isTrue);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(await StorageManager.getMushaf(), 'indopak_tajweed');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('only an inactive download can be removed after confirmation', (
    tester,
  ) async {
    final docs = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('offload');
      for (final id in ['indopak_tajweed', 'madani_1441h_15']) {
        writeTestMushaf(dir, id);
      }
      return dir;
    });
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => docs!.path,
    );
    addTearDown(() async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
      await tester.runAsync(() => docs!.delete(recursive: true));
    });
    SharedPreferences.setMockInitialValues({
      'indopak_tajweed_version3': 1,
      'madani_1441h_15_version3': 1,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: const MushafPicker(selected: 'indopak_tajweed'),
      ),
    );
    await pumpUntil(tester, find.text('Downloaded'));
    await tester.tap(find.text('In use'));
    await tester.pumpAndSettle();
    expect(find.text('Remove download'), findsNothing);
    await tester.ensureVisible(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Downloaded'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remove download'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove download'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();
    expect(Directory('${docs!.path}/madani_1441h_15').existsSync(), isTrue);
    await tester.tap(find.text('Remove download'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pump();
    await pumpUntil(tester, find.text('117 MB'));
    expect(Directory('${docs.path}/madani_1441h_15').existsSync(), isFalse);
    expect(Directory('${docs.path}/indopak_tajweed').existsSync(), isTrue);
    expect(find.text('Downloaded'), findsNothing);
  });

  testWidgets(
    'switches offline and saves the position before leaving Settings',
    (tester) async {
      final docs = await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('picker');
        writeTestMushaf(dir, 'indopak_classic_11');
        return dir;
      });
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => docs!.path,
      );
      addTearDown(() async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
        await tester.runAsync(() => docs!.delete(recursive: true));
      });
      SharedPreferences.setMockInitialValues({
        'indopak_classic_11_version3': 1,
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.blackDark.toThemeData(),
          home: const Settings(
            readerMushaf: 'indopak_tajweed',
            readerPage: 842,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick Mushaf'));
      await tester.pumpAndSettle();
      await pumpUntil(tester, find.text('Downloaded'));
      await tester.tap(find.byKey(const ValueKey('mushaf-indopak_classic_11')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use this Mushaf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this Mushaf'));
      await tester.pump();
      await pumpUntil(tester, find.byType(Settings));
      expect(await StorageManager.getMushaf(), 'indopak_classic_11');
      expect(await StorageManager.getCurrentPage(), greaterThan(851));
      expect(find.byType(MushafPicker), findsNothing);
      expect(find.text('Indo-Pak Classic (11 lines)'), findsOneWidget);
    },
  );

  testWidgets('large type, narrow screens and landscape fit the picker', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: const MushafPicker(selected: 'madani'),
      ),
    );
    for (final size in [
      const Size(320, 568),
      const Size(844, 390),
      const Size(1100, 820),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
