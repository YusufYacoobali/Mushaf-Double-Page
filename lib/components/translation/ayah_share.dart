import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:share_plus/share_plus.dart';

import '../../models/quran_audio.dart' show quranSurahs, quranAyahCounts;
import '../../utils/app_palette.dart';
import '../../utils/app_review.dart';
import '../../utils/audio_artwork.dart' show audioArtworkAsset;
import '../../utils/quran_arabic_style.dart';
import '../../utils/translation_preferences.dart';
import 'translation_content.dart';

/// Share a single ayah, without capturing the UI, notes or commentary.
/// Pass the menu [button] context for a compact iPad popover anchor.
Future<void> shareAyah(
  BuildContext button,
  TranslationAyah item,
  TranslationPreferencesData preferences,
) async {
  final arabic = preferences.showArabic ? item.arabic : '';
  final translation = item.translations.entries
      .where((e) => e.value.trim().isNotEmpty)
      .firstOrNull;
  final apple =
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
  final app = apple ? 'Quran Dual Page' : 'Quran Double Page';
  final link = apple ? AppReview.iosAppStoreUrl : AppReview.androidPlayStoreUrl;

  void notify(String message) {
    ScaffoldMessenger.maybeOf(button)?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  if (item.surah < 1 ||
      item.surah > quranSurahs.length ||
      item.ayah < 1 ||
      item.ayah > quranAyahCounts[item.surah - 1] ||
      (arabic.trim().isEmpty && translation == null)) {
    notify('No ayah text is available to share.');
    return;
  }

  final name = quranSurahs[item.surah - 1].name;
  final title = 'Quran ${item.reference} · $name';
  final route = ModalRoute.of(button);

  // Rendering can fail on devices with a small texture limit. A full citation
  // is preferable to a cropped image or a missing ayah.
  Uint8List? bytes;
  try {
    bytes = await _Card(AppPalette.of(button).isDark).render(
      '$name   ·   ${item.reference}',
      app,
      arabic,
      preferences.arabicScript,
      translation,
    );
  } catch (_) {
    bytes = null;
  }

  final filename = 'Quran-${item.surah}-${item.ayah}.png';
  Future<void> send(Uint8List? image) async {
    if (!button.mounted || route?.isCurrent == false) return;
    final box = button.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final view = View.of(button);
    final viewport = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    final origin = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    ).intersect(viewport);
    if (!origin.isFinite || origin.isEmpty) return;
    await SharePlus.instance.share(
      ShareParams(
        subject: title,
        title: title,
        sharePositionOrigin: origin,
        files: image == null
            ? null
            : [XFile.fromData(image, mimeType: 'image/png')],
        fileNameOverrides: image == null ? null : [filename],
        text: image == null
            ? '${item.citation(includeArabic: preferences.showArabic)}\n\n$app\n$link'
            : '$title\n$link',
      ),
    );
  }

  // Some platforms only support text. Never retry a dismissal, which
  // share_plus reports as a normal result.
  if (bytes != null) {
    try {
      await send(bytes);
      return;
    } catch (_) {
      // Try the plain citation below.
    }
  }
  try {
    await send(null);
  } catch (_) {
    if (button.mounted) notify('Couldn’t open sharing. Try Copy ayah instead.');
  }
}

/// Fixed export resolution, independent of screen size or accessibility zoom.
/// Keep the exact shaped strings from the Study loader in whole paragraphs.
class _Card {
  _Card(this.dark);
  final bool dark;
  static const _width = 1080.0;
  static const _margin = 98.0;
  static const _line = _width - _margin * 2;

  Color get _gold => dark ? const Color(0xffe7c991) : const Color(0xff80602e);
  Color get _ink => dark ? const Color(0xfffff9ed) : const Color(0xff211e1a);
  Color get _soft => dark ? const Color(0xffdfd6c7) : const Color(0xff494138);

  Future<Uint8List?> render(
    String heading,
    String app,
    String arabic,
    String script,
    MapEntry<String, String>? translation,
  ) async {
    final title = TextPainter();
    final verse = TextPainter();
    final meaning = TextPainter();
    final source = TextPainter();
    final footer = TextPainter();
    ui.Image? logo;
    try {
      _layout(
        title,
        heading.toUpperCase(),
        35,
        _gold,
        weight: FontWeight.w600,
        spacing: 3,
      );
      _layout(footer, app, 28, _soft, weight: FontWeight.w500, spacing: 1);
      if (translation != null) {
        _layout(source, translation.key, 30, _gold, weight: FontWeight.w500);
      }
      final hasVerse = arabic.trim().isNotEmpty;
      final both = hasVerse && translation != null;
      var content = 0.0;
      for (final size in [108.0, 90.0, 76.0, 64.0, 54.0, 48.0]) {
        content = 0;
        if (hasVerse) {
          _layout(
            verse,
            arabic,
            size,
            _ink,
            rtl: true,
            font: QuranArabicStyle.fontFamily(script),
            // Leave room for the high stop signs above stacked vowels.
            height: script == 'indopak' ? 2.04 : 2.3,
            locale: const Locale('ar'),
          );
          content += verse.height;
        }
        if (both) content += 108;
        if (translation != null) {
          final urdu = translation.key.contains('Urdu');
          final hindi = translation.key.contains('Hindi');
          final typeSize = (size * .52).clamp(32.0, hasVerse ? 46.0 : 56.0);
          _layout(
            meaning,
            translation.value,
            urdu ? typeSize * 1.25 : typeSize,
            _soft,
            rtl: urdu,
            font: urdu ? 'NotoNaskh' : 'Inter',
            locale: urdu
                ? const Locale('ur')
                : hindi
                ? const Locale('hi')
                : null,
            height: urdu ? 1.8 : 1.48,
          );
          content += meaning.height + 30 + source.height;
        }
        // Aim for a square or 4:5 image. Longer verses grow vertically
        // to maintain a legible minimum type size.
        if (content <= 930) break;
      }
      final height = math.max(1080, (content + 420).ceil());
      if (height > 4096) return null;

      logo = await _loadLogo();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      _paper(canvas, height.toDouble());
      title.paint(canvas, Offset(_margin, 136 - title.height / 2));
      var y = (height - content) / 2;
      if (hasVerse) {
        verse.paint(canvas, Offset(_margin, y));
        y += verse.height;
      }
      if (both) {
        _divider(canvas, y + 54);
        y += 108;
      }
      if (translation != null) {
        meaning.paint(canvas, Offset(_margin, y));
        source.paint(canvas, Offset(_margin, y + meaning.height + 30));
      }
      _footer(canvas, height - 116.0, footer, logo);
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(_width.toInt(), height);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          return data?.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      logo?.dispose();
      for (final painter in [title, verse, meaning, source, footer]) {
        painter.dispose();
      }
    }
  }

  Future<ui.Image?> _loadLogo() async {
    try {
      // The bundled media artwork is the full-resolution app icon.
      final data = await rootBundle.load(audioArtworkAsset);
      return await decodeImageFromList(Uint8List.sublistView(data));
    } catch (_) {
      // Keep the complete card and app name if the icon cannot be decoded.
      return null;
    }
  }

  void _footer(Canvas canvas, double y, TextPainter name, ui.Image? logo) {
    // The name is already centered. Shift it half the icon and gap to center
    // the pair with either platform's app name.
    const size = 56.0;
    final shift = logo == null ? 0.0 : (size + 14) / 2;
    if (logo != null) {
      final bounds = Rect.fromLTWH(
        (_width - name.maxIntrinsicWidth) / 2 - shift,
        y - size / 2,
        size,
        size,
      );
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(bounds, const Radius.circular(12)),
      );
      paintImage(
        canvas: canvas,
        rect: bounds,
        image: logo,
        fit: BoxFit.contain,
      );
      canvas.restore();
    }
    name.paint(canvas, Offset(_margin + shift, y - name.height / 2));
  }

  void _layout(
    TextPainter painter,
    String value,
    double size,
    Color color, {
    bool rtl = false,
    String font = 'Inter',
    FontWeight weight = FontWeight.w400,
    double height = 1.3,
    double? spacing,
    Locale? locale,
  }) {
    painter
      ..textDirection = rtl ? TextDirection.rtl : TextDirection.ltr
      ..textAlign = TextAlign.center
      ..text = TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: font,
          locale: locale,
          fontFamilyFallback: locale?.languageCode == 'hi'
              ? const ['Noto Sans Devanagari', 'Kohinoor Devanagari']
              : null,
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: height,
          letterSpacing: spacing,
        ),
      )
      ..layout(minWidth: _line, maxWidth: _line);
    final lines = painter.computeLineMetrics();
    // Long paragraphs are easier to track from a consistent edge.
    if (lines.length > 4) {
      painter
        ..textAlign = TextAlign.start
        ..layout(minWidth: _line, maxWidth: _line);
    }
  }

  void _paper(Canvas canvas, double height) {
    final page = Rect.fromLTWH(0, 0, _width, height);
    final background = RadialGradient(
      center: const Alignment(-.25, -.4),
      radius: 1.25,
      colors: dark
          ? const [Color(0xff302b25), Color(0xff171615)]
          : const [Color(0xfffffdf7), Color(0xfff5eddd)],
    );
    canvas.drawRect(page, Paint()..shader = background.createShader(page));
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = _gold.withValues(alpha: .62);
    canvas.drawRect(page.deflate(36), pen);
    pen.strokeWidth = 1;
    canvas.drawRect(page.deflate(46), pen);
    canvas.save();
    canvas.clipRect(page.deflate(46));
    for (final corner in [
      page.topLeft,
      page.topRight,
      page.bottomLeft,
      page.bottomRight,
    ]) {
      canvas.save();
      canvas.translate(corner.dx, corner.dy);
      final ray = Path()
        ..moveTo(0, 206)
        ..lineTo(20, 147)
        ..lineTo(0, 68)
        ..lineTo(-20, 147)
        ..close();
      pen
        ..color = _gold.withValues(alpha: .24)
        ..strokeWidth = 2;
      for (int i = 0; i < 24; i++) {
        canvas.drawPath(ray, pen);
        canvas.rotate(math.pi / 12);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _divider(Canvas canvas, double y) {
    canvas.save();
    canvas.translate(_width / 2, y);
    final pen = Paint()
      ..color = _gold
      ..strokeWidth = 2;
    for (final side in [-1.0, 1.0]) {
      canvas.drawLine(Offset(side * 43, 0), Offset(side * 143, 0), pen);
      canvas.drawCircle(Offset(side * 150, 0), 3, pen);
    }
    canvas.drawCircle(Offset.zero, 5, pen);
    pen.style = PaintingStyle.stroke;
    const square = Rect.fromLTWH(-18, -18, 36, 36);
    canvas.drawRect(square, pen);
    canvas.rotate(math.pi / 4);
    canvas.drawRect(square, pen);
    canvas.restore();
  }
}
