import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/edition_preview.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';

void main() {
  final edition = MushafEdition.of(MushafEdition.replacementId);
  Future<void> tap(WidgetTester t, String label) async {
    final action = find.text(label);
    await t.ensureVisible(action);
    await t.pumpAndSettle();
    await t.tap(action);
    await t.pumpAndSettle();
  }

  Future<void> show(
    WidgetTester t, {
    required Future<void> Function(MushafProgressCallback) install,
    required Future<void> Function(bool) select,
    double scale = 1,
    bool installed = false,
    bool upgrading = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppPalette.blackDark.toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(),
      ),
    );
    showDialog<Object>(
      context: t.element(find.byType(Scaffold)),
      builder: (_) => EditionPreview(
        edition: edition,
        current: false,
        installed: installed,
        damaged: false,
        classicPage: upgrading ? 102 : null,
        savedPage: upgrading ? 55 : null,
        select: select,
        install: install,
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('sample zoom is centred, reversible and resets on rotation', (
    t,
  ) async {
    await show(
      t,
      scale: 1.6,
      install: (_) => fail('Preview must not start a download'),
      select: (_) => fail('Preview must not change the edition'),
    );
    final viewer = find.byType(InteractiveViewer);
    final zoom = t.widget<InteractiveViewer>(viewer).transformationController!;
    final center = t.getSize(viewer).center(Offset.zero);
    expect(zoom.value.isIdentity(), isTrue);
    final enlarge = find.byTooltip('Zoom sample');
    await t.tap(enlarge);
    await t.pumpAndSettle();
    expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
    expect((zoom.toScene(center) - center).distance, lessThan(.01));
    await t.tap(find.byTooltip('Reset sample zoom'));
    await t.pumpAndSettle();
    expect(zoom.value.isIdentity(), isTrue);
    await t.tap(enlarge);
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(568, 320);
    await t.pumpAndSettle();
    expect(zoom.value.isIdentity(), isTrue);
    await tap(t, 'Cancel');
    expect(find.byType(EditionPreview), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Back from remove returns to the same preview and choice', (
    t,
  ) async {
    bool? resume;
    await show(
      t,
      installed: true,
      upgrading: true,
      install: (_) => fail('Installed copy cannot download again'),
      select: (value) async => resume = value,
    );
    await tap(t, 'Continue from Classic page 99');
    expect(
      find.textContaining('replaces your saved 1441H position'),
      findsOneWidget,
    );
    await tap(t, 'Remove download');
    expect(find.text('Remove download?'), findsOneWidget);
    t.view.physicalSize = const Size(568, 320);
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Remove download?'), findsNothing);
    expect(
      find.textContaining('replaces your saved 1441H position'),
      findsOneWidget,
    );
    await tap(t, 'Use this Mushaf');
    expect(resume, isFalse);
    expect(find.byType(EditionPreview), findsNothing);
  });

  testWidgets(
    'cancel during download never selects a copy even if the transfer wins',
    (t) async {
      var cancels = 0;
      final download = Completer<void>();
      await show(
        t,
        scale: 2,
        install: (report) {
          report(
            MushafDownloadProgress('Downloading Mushaf 40%', .4, () async {
              cancels++;
              return false;
            }),
          );
          return download.future;
        },
        select: (_) => fail('Cancellation must leave the reader untouched'),
      );
      await tap(t, 'Download and use · 117 MB');
      expect(find.text('Downloading Mushaf 40%'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(EditionPreview), findsOneWidget);
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      await tap(t, 'Cancel download');
      expect(cancels, 1);
      download.complete();
      await t.pumpAndSettle();
      expect(find.text('Use this Mushaf'), findsOneWidget);
      await tap(t, 'Cancel');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'a failed download is retryable, a failed switch reuses the installed copy',
    (t) async {
      int installs = 0, selections = 0;
      await show(
        t,
        install: (report) async {
          installs++;
          if (installs == 1) throw StateError('offline');
        },
        select: (_) async {
          selections++;
          if (selections == 1) throw StateError('read-only preferences');
        },
      );
      await tap(t, 'Download and use · 117 MB');
      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(selections, 0);
      await tap(t, 'Download and use · 117 MB');
      expect(find.textContaining('Your copy is downloaded'), findsOneWidget);
      await tap(t, 'Use this Mushaf');
      expect(installs, 2);
      expect(selections, 2);
      expect(find.byType(EditionPreview), findsNothing);
    },
  );
}
