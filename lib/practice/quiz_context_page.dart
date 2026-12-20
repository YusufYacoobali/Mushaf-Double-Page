import 'dart:io';

import 'package:flutter/material.dart';

import '../bridges/bridge_scan.dart';
import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/page_ayah_index.dart';
import '../utils/surah_mapper.dart';

/// Read beside a revealed answer without moving the main reader's cursor.
/// The initial leaf is explicit because a split ayah can span several scans.
class QuizContextPage extends StatefulWidget {
  const QuizContextPage({
    super.key,
    required this.mushaf,
    required this.surah,
    required this.ayah,
    required this.page,
  });

  final String mushaf;
  final int surah, ayah, page;

  @override
  State<QuizContextPage> createState() => _QuizContextPageState();
}

class _QuizContextPageState extends State<QuizContextPage> {
  late final _edition = MushafEdition.of(widget.mushaf);
  late final _ready = _load();
  late int _page = widget.page;

  Future<(Directory, bool, bool)> _load() async {
    final (directory, inverted) = await prepareScans(_edition.id);
    return (
      directory,
      inverted,
      await StorageManager.getAyahHighlightingEnabled(),
    );
  }

  Widget _controls({required bool loaded}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            IconButton.filledTonal(
              tooltip: 'Next page',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: loaded && _page < _edition.lastAyahPage
                  ? () => setState(() => _page++)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Back to quiz'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filledTonal(
              tooltip: 'Previous page',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: loaded && _page > _edition.firstAyahPage
                  ? () => setState(() => _page--)
                  : null,
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _ready,
    builder: (context, snapshot) {
      final number = _edition.printedNumber(_page);
      if (!snapshot.hasData) {
        return AdaptiveSurface(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: glassAppBar(context, 'Page $number'),
            body: Center(
              child: snapshot.hasError
                  ? const SingleChildScrollView(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Could not open this page. Check your download in Pick Mushaf.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : const CircularProgressIndicator(),
            ),
            bottomNavigationBar: _controls(loaded: false),
          ),
        );
      }
      final (directory, inverted, highlight) = snapshot.requireData;
      final id = _edition.id;
      final selected = PageAyahIndex.containsAyah(
        _page,
        widget.surah,
        widget.ayah,
        mushaf: id,
      );
      final first = PageAyahIndex.segmentsForPage(_page, mushaf: id).first;
      final surah = selected ? widget.surah : first[0];
      final ayah = selected ? widget.ayah : first[1];
      return ScanViewer(
        key: ValueKey(_page),
        number: number,
        subtitle: '${surahNameFromNumber(surah, id)} · $surah:$ayah',
        file: File('${directory.path}/$id/$_page.webp'),
        ratio: AyahRectIndex.pageAspectRatio(id, _page) ?? _edition.aspectRatio,
        inverted: inverted,
        reveal: true,
        highlights: selected && highlight
            ? AyahRectIndex.rectsFor(_page, surah, ayah, mushaf: id)
            : const [],
        footer: _controls(loaded: true),
      );
    },
  );
}
