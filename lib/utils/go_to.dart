import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../models/quran_audio.dart';
import 'app_motion.dart';
import 'app_palette.dart';
import 'page_ayah_index.dart';
import 'surah_mapper.dart';

typedef JumpTarget = ({int page, int? surah, int? ayah});

/// Reader-facing page numbers exclude the covers and front matter.
class GoToDialog extends StatefulWidget {
  const GoToDialog({
    super.key,
    required this.mushaf,
    required this.page,
    required this.surah,
  });

  final String mushaf;
  final int page;
  final int? surah;

  Future<JumpTarget?> open(BuildContext context) => showDialog<JumpTarget>(
    context: context,
    anchorPoint: const Offset(double.maxFinite, 0),
    animationStyle: AppMotion.style(context),
    builder: (_) => this,
  );

  @override
  State<GoToDialog> createState() => _GoToDialogState();
}

class _GoToDialogState extends State<GoToDialog> {
  late final edition = MushafEdition.of(widget.mushaf);
  late final TextEditingController _surah, _ayah, _page;
  bool _byPage = false;

  @override
  void initState() {
    super.initState();
    final current = widget.page.clamp(
      edition.firstAyahPage,
      edition.lastAyahPage,
    );
    final segments = PageAyahIndex.segmentsForPage(
      current,
      mushaf: widget.mushaf,
    );
    final segment =
        segments.where((s) => s.first == widget.surah).firstOrNull ??
        segments.firstOrNull;
    _surah = TextEditingController(text: '${segment?[0] ?? 1}');
    _ayah = TextEditingController(text: '${segment?[1] ?? 1}');
    _page = TextEditingController(text: '${edition.printedNumber(current)}');
  }

  @override
  void dispose() {
    _surah.dispose();
    _ayah.dispose();
    _page.dispose();
    super.dispose();
  }

  int _number(TextEditingController field) {
    final digits = field.text.replaceAllMapped(
      RegExp('[٠-٩۰-۹]'),
      (match) => (match[0]!.codeUnitAt(0) & 15).toString(),
    );
    return int.tryParse(digits) ?? 0;
  }

  Widget _field(
    String id,
    String label,
    TextEditingController field,
    VoidCallback onSubmit,
  ) {
    final p = AppPalette.of(context);
    final isSurah = field == _surah;
    final maxDigits = field == _page
        ? edition.printedNumber(edition.lastAyahPage).toString().length
        : 3;
    return TextField(
      key: ValueKey('go-to-$id'),
      controller: field,
      keyboardType: TextInputType.number,
      textInputAction: isSurah ? TextInputAction.next : TextInputAction.go,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: p.surfaceText,
        fontWeight: FontWeight.w600,
        fontSize: 18,
      ),
      onTap: () => field.selection = TextSelection(
        baseOffset: 0,
        extentOffset: field.text.length,
      ),
      inputFormatters: [
        TextInputFormatter.withFunction(
          (oldValue, newValue) =>
              newValue.text.length <= maxDigits &&
                  RegExp(r'^[0-9٠-٩۰-۹]*$').hasMatch(newValue.text)
              ? newValue
              : oldValue,
        ),
      ],
      onChanged: (_) => setState(() {}),
      onSubmitted: isSurah
          ? (_) {
              _ayah.selection = TextSelection(
                baseOffset: 0,
                extentOffset: _ayah.text.length,
              );
            }
          : (_) => onSubmit(),
      decoration: InputDecoration(
        labelText: label,
        fillColor: p.surfaceRaised,
        filled: true,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final surah = _number(_surah);
    final ayah = _number(_ayah);
    final printed = _number(_page);
    final first = edition.firstPrintedNumber;
    final last = edition.printedNumber(edition.lastAyahPage);
    final count = surah > 0 && surah <= quranAyahCounts.length
        ? quranAyahCounts[surah - 1]
        : null;
    JumpTarget? target;
    String note;
    if (_byPage) {
      final file = printed - first + edition.firstAyahPage;
      final segment = PageAyahIndex.segmentsForPage(
        file,
        mushaf: widget.mushaf,
      ).firstOrNull;
      if (segment == null) {
        note = 'Enter a printed page from $first to $last.';
      } else {
        target = (page: file, surah: null, ayah: null);
        note =
            '${surahNameFromNumber(segment[0], widget.mushaf)} · ${segment[0]}:${segment[1]}';
      }
    } else if (count == null) {
      note = 'Enter a surah from 1 to 114.';
    } else {
      final name = surahNameFromNumber(surah, widget.mushaf);
      final file = PageAyahIndex.pageOfAyah(surah, ayah, mushaf: widget.mushaf);
      if (ayah < 1 || ayah > count || file == null) {
        note = '$name · Enter an ayah from 1 to $count.';
      } else {
        target = (page: file, surah: surah, ayah: ayah);
        note = '$name · $surah:$ayah · p. ${edition.printedNumber(file)}';
      }
    }
    void go() {
      if (target != null) Navigator.pop(context, target);
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      constraints: const BoxConstraints(maxWidth: 400),
      child: GlassPanel(
        floating: true,
        readerOverlay: true,
        radius: 28,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Go to',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: p.surfaceText,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cancel',
                    icon: Icon(Icons.close_rounded, color: p.surfaceMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Ayah')),
                  ButtonSegment(value: true, label: Text('Page')),
                ],
                selected: {_byPage},
                onSelectionChanged: (values) {
                  FocusScope.of(context).unfocus();
                  setState(() => _byPage = values.single);
                },
              ),
              const SizedBox(height: 18),
              if (_byPage)
                _field('page', 'Printed page', _page, go)
              else
                Row(
                  children: [
                    Expanded(child: _field('surah', 'Surah', _surah, go)),
                    const SizedBox(width: 12),
                    Expanded(child: _field('ayah', 'Ayah', _ayah, go)),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    note,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: target == null
                          ? Theme.of(context).colorScheme.error
                          : p.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  backgroundColor: const Color(0xff17483e),
                  foregroundColor: Colors.white,
                ),
                label: const Text('Go'),
                icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: target == null ? null : go,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
