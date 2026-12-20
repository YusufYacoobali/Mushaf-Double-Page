import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../practice/recall_cover.dart';
import '../utils/app_palette.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/page_ayah_index.dart';
import 'bridge_scan.dart';
import 'page_turn.dart';

/// A page-turn question always uses the reader's scans. The next scan is
/// absent from the widget and accessibility trees until the user reveals it.
class PageTurnView extends StatefulWidget {
  const PageTurnView({
    super.key,
    required this.mushaf,
    required this.page,
    required this.revealed,
    this.onRead,
  });

  final String mushaf;
  final int page;
  final bool revealed;
  final VoidCallback? onRead;

  @override
  State<PageTurnView> createState() => _PageTurnViewState();
}

class _PageTurnViewState extends State<PageTurnView> {
  late final _scans = _prepare();
  final _answer = GlobalKey();

  Future<(Directory, bool)> _prepare() async {
    await Future.wait([
      PageAyahIndex.ensureLoaded(widget.mushaf),
      AyahRectIndex.ensureLoaded(widget.mushaf),
    ]);
    return (
      await getApplicationDocumentsDirectory(),
      await StorageManager.getDarkMode(),
    );
  }

  @override
  void didUpdateWidget(PageTurnView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revealed && !oldWidget.revealed) {
      // On small phones and at large text sizes the two scans can be taller
      // than the viewport. Bring the top of the answer into view.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final answer = _answer.currentContext;
        if (answer != null) Scrollable.ensureVisible(answer);
      });
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _scans,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(24),
            child: Text(
              'Could not open these pages. Check your download in Pick Mushaf.',
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final (directory, inverted) = snapshot.requireData;
      final turn = PageTurn(MushafEdition.of(widget.mushaf), widget.page);
      return LayoutBuilder(
        builder: (context, box) {
          final wide =
              box.maxWidth >= MediaQuery.textScalerOf(context).scale(560);
          final height = box.maxHeight;
          final paired = widget.revealed && !wide;
          // Leave room for the page headings, cover or context link, and
          // grading buttons. Keep the page edges readable on short screens.
          final maxScanHeight = wide
              ? (height - 96).clamp(105.0, 420.0)
              : paired
              ? ((height - 230) / 2).clamp(145.0, 380.0)
              : (height - 238).clamp(170.0, 475.0);
          Widget scan(bool reveal) => BridgeScan(
            turn: turn,
            reveal: reveal,
            directory: directory,
            inverted: inverted,
            maxScanHeight: maxScanHeight,
          );
          final cue = scan(false);
          final answer = widget.revealed
              ? KeyedSubtree(key: _answer, child: scan(true))
              : _coveredPage(turn);
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (height - 12).clamp(0, double.infinity),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 840 : 500),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (wide)
                        Row(
                          textDirection: TextDirection.rtl,
                          crossAxisAlignment: widget.revealed
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.center,
                          children: [
                            Expanded(child: cue),
                            const SizedBox(width: 12),
                            Expanded(child: answer),
                          ],
                        )
                      else ...[
                        cue,
                        const SizedBox(height: 12),
                        answer,
                      ],
                      if (widget.revealed && widget.onRead != null)
                        TextButton.icon(
                          onPressed: widget.onRead,
                          icon: const Icon(Icons.menu_book_rounded),
                          label: const Text('Read in context'),
                        )
                      else if (!widget.revealed && !wide) ...[
                        const SizedBox(height: 12),
                        Text(
                          turn.edition.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppPalette.of(context).muted),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  Widget _coveredPage(PageTurn turn) => RecallCover(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Icon(
                Icons.auto_stories_outlined,
                color: RecallCover.gold,
                size: 22,
              ),
              Text(
                'Page ${turn.edition.printedNumber(turn.next)}',
                style: const TextStyle(
                  color: RecallCover.gold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            turn.continues
                ? 'Continue the ayah from memory.'
                : 'Recite the opening from memory.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}
