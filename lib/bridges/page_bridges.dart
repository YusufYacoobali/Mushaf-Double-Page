import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../components/glass.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/page_ayah_index.dart';
import 'bridge_scan.dart';
import 'page_turn.dart';

/// Only offered after grading is unlocked. Loading the scan pair here keeps
/// both the answer and any printed catchwords out of the prompt.
Future<void> showPageTurn(
  BuildContext context, {
  required String mushaf,
  required int page,
}) async {
  final turn = PageTurn(MushafEdition.of(mushaf), page);
  // Hold one load across rotation and any rebuilds of the modal route.
  late final scans = _prepare(mushaf);
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: AppMotion.style(context),
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 920),
    builder: (context) {
      final p = AppPalette.of(context);
      final next = turn.edition.printedNumber(turn.next);
      return GlassSheet(
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 6, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Pages ${turn.printed}–$next',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                    ),
                    const CloseButton(),
                  ],
                ),
              ),
              Flexible(
                child: FutureBuilder(
                  future: scans,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Could not open these pages. Check your download in Pick Mushaf.',
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const LinearProgressIndicator();
                    }
                    final (directory, inverted) = snapshot.requireData;
                    return LayoutBuilder(
                      builder: (context, box) {
                        final wide =
                            box.maxWidth >=
                            MediaQuery.textScalerOf(context).scale(590);
                        Widget scan(bool reveal) => BridgeScan(
                          turn: turn,
                          reveal: reveal,
                          directory: directory,
                          inverted: inverted,
                          openingHeight: wide
                              ? (box.maxHeight - 108).clamp(112, 270)
                              : null,
                        );
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                          child: wide
                              ? Row(
                                  textDirection: TextDirection.rtl,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: scan(false)),
                                    const SizedBox(width: 12),
                                    Expanded(child: scan(true)),
                                  ],
                                )
                              : Column(
                                  children: [
                                    scan(false),
                                    const SizedBox(height: 12),
                                    scan(true),
                                  ],
                                ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<(Directory, bool)> _prepare(String mushaf) async {
  await Future.wait([
    PageAyahIndex.ensureLoaded(mushaf),
    AyahRectIndex.ensureLoaded(mushaf),
  ]);
  return (
    await getApplicationDocumentsDirectory(),
    await StorageManager.getDarkMode(),
  );
}
