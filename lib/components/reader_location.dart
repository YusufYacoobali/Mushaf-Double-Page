import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/mushaf_edition.dart';
import '../utils/juz_quarters.dart';
import '../utils/page_ayah_index.dart';
import '../utils/reader_layout.dart';
import '../utils/surah_mapper.dart';

/// A running head in the unused margin of a portrait scan. This is painted
/// beneath the reader so a pinch or page turn can never obscure the script.
class ReaderLocation extends StatelessWidget {
  const ReaderLocation({
    super.key,
    required this.layout,
    required this.scale,
    required this.edition,
    required this.page,
    required this.onWhite,
    this.selected,
    this.pageKey,
    this.onJump,
  });

  final ReaderLayout layout;
  final double scale;
  final MushafEdition edition;
  final int page;
  final bool onWhite;
  final VerseReference? selected;
  final GlobalKey? pageKey;
  final VoidCallback? onJump;

  static (int, int) division(VerseReference verse, {required bool madani}) {
    final quarters = madani ? madaniJuzQuarters : indopakJuzQuarters;
    for (var j = quarters.length - 1; j >= 0; j--) {
      for (var q = 3; q >= 0; q--) {
        final (s, a) = quarters[j][q];
        if (s < verse.$1 || (s == verse.$1 && a <= verse.$2)) {
          return (j + 1, q + 1);
        }
      }
    }
    return (1, 1);
  }

  @override
  Widget build(BuildContext context) {
    if (!layout.singlePage ||
        layout.sizing != ReaderPageSizing.portraitHeight) {
      return const SizedBox.shrink();
    }
    final full = layout.pageRegions.single;
    final region = layout.controlsRegion;
    final top = math.max(full.top, region.top);
    final height = full.top + full.height * (1 - scale) / 2 - top;
    if (height < 62 || region.width < 260) return const SizedBox.shrink();
    final segments = PageAyahIndex.segmentsForPage(page, mushaf: edition.id);
    if (segments.isEmpty) return const SizedBox.shrink();
    final [s, first, last] = segments.first;
    final verse = selected ?? (s, first);
    final (juz, quarter) = division(verse, madani: edition.isMadani);
    final name = surahNameFromNumber(verse.$1, edition.id);
    final range = selected != null
        ? 'Ayah ${verse.$2}'
        : segments.length > 1
        ? '$s:$first – ${segments.last[0]}:${segments.last[2]}'
        : first == last
        ? 'Ayah $first'
        : 'Ayahs $first–$last';
    final ink = onWhite ? const Color(0xff153f37) : const Color(0xfff8f2e6);
    final gold = onWhite ? const Color(0xff765629) : const Color(0xffd5b886);
    final number = edition.printedNumber(page);

    Widget side(String title, String caption, {bool right = false}) => Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: right ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: right
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w600,
                fontSize: 17,
                letterSpacing: -.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              caption,
              style: TextStyle(
                color: gold,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
    return Positioned(
      top: top,
      height: height,
      left: region.left + 20,
      width: region.width - 40,
      child: Semantics(
        button: onJump != null,
        onTap: onJump,
        hint: onJump == null ? null : 'Go to ayah or printed page',
        container: true,
        excludeSemantics: true,
        label: '$name, $range, page $number, Juz $juz, quarter $quarter',
        child: IgnorePointer(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 60),
              child: Row(
                children: [
                  side(name, range),
                  CustomPaint(
                    key: pageKey,
                    painter: _PageMedallion(gold),
                    child: SizedBox(
                      width: 90,
                      height: 58,
                      child: Center(
                        child: SizedBox(
                          width: 32,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$number',
                              style: TextStyle(
                                color: ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  side('Juz $juz', 'Quarter $quarter of 4', right: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageMedallion extends CustomPainter {
  const _PageMedallion(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final brush = Paint()
      ..color = color.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final square = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-19, -19, 38, 38),
      const Radius.circular(5),
    );
    canvas.drawRRect(square, brush);
    canvas.save();
    canvas.rotate(math.pi / 4);
    canvas.drawRRect(square, brush);
    canvas.restore();
    for (final direction in [-1.0, 1.0]) {
      canvas.drawLine(
        Offset(direction * 28, 0),
        Offset(direction * 38, 0),
        brush,
      );
      canvas.drawCircle(Offset(direction * 38, 0), 1.35, brush);
    }
  }

  @override
  bool shouldRepaint(_PageMedallion oldDelegate) => oldDelegate.color != color;
}
