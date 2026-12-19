import 'package:flutter/material.dart';

import '../../utils/app_palette.dart';
import '../../utils/surah_mapper.dart';
import '../../utils/surah_summary_manager.dart';
import '../glass.dart';

class SurahSummarySheet extends StatefulWidget {
  final SurahRange surah;
  final String fontSize;
  const SurahSummarySheet({
    super.key,
    required this.surah,
    required this.fontSize,
  });

  @override
  State<SurahSummarySheet> createState() => _SurahSummarySheetState();
}

class _SurahSummarySheetState extends State<SurahSummarySheet> {
  bool _urdu = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    // Study can be opened before the reader has preloaded its summaries.
    if (SurahSummaryManager.get(widget.surah.surah) == null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await SurahSummaryManager.load();
    } catch (_) {
      // Keep the rest of Study usable when this asset cannot be opened.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final sections = SurahSummaryManager.get(
      widget.surah.surah,
      urdu: _urdu,
    )?.sections;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: MediaQuery.sizeOf(context).height < 480 ? .92 : .76,
      minChildSize: .4,
      maxChildSize: .95,
      builder: (context, controller) => GlassSheet(
        // Keep the controls in the same scroll view as the text so even a
        // partially collapsed landscape sheet can reach every action.
        child: Scrollbar(
          controller: controller,
          radius: const Radius.circular(10),
          child: ListView(
            controller: controller,
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            children: [
              _header(p),
              const Divider(height: 24),
              if (_loading)
                const LinearProgressIndicator()
              else if (sections == null || sections.isEmpty)
                Column(
                  children: [
                    const Text('No summary available'),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Try again'),
                    ),
                  ],
                )
              else
                for (final section in sections)
                  for (final paragraph in section.text.split('\n\n'))
                    if (paragraph.trim().isNotEmpty)
                      _paragraph(p, paragraph.trim(), section.isHeading),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppPalette p) {
    final size = MediaQuery.sizeOf(context);
    final short =
        size.width >= 560 &&
        size.height < 500 &&
        MediaQuery.textScalerOf(context).scale(16) <= 20;
    final languages = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final urdu in [false, true])
          Semantics(
            selected: urdu == _urdu,
            inMutuallyExclusiveGroup: true,
            child: TextButton(
              onPressed: () => setState(() => _urdu = urdu),
              style: TextButton.styleFrom(
                minimumSize: const Size(98, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                backgroundColor: urdu == _urdu ? p.accent : p.surfaceRaised,
                foregroundColor: urdu == _urdu ? p.onAccent : p.surfaceText,
              ),
              child: Text(
                urdu ? 'اردو' : 'English',
                textDirection: urdu ? TextDirection.rtl : TextDirection.ltr,
                style: TextStyle(
                  fontFamily: urdu ? 'NotoNaskh' : null,
                  fontSize: urdu ? 18 : 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: p.border,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      widget.surah.name,
                      style: TextStyle(
                        color: p.text,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    'Summary',
                    style: TextStyle(color: p.surfaceMuted, fontSize: 14),
                  ),
                ],
              ),
            ),
            if (short) languages,
            IconButton(
              tooltip: 'Close summary',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        if (!short) ...[const SizedBox(height: 14), languages],
      ],
    );
  }

  Widget _paragraph(AppPalette p, String text, bool heading) {
    final size = switch (widget.fontSize) {
      'Small' => 14.0,
      'Large' => 18.0,
      _ => 16.0,
    };
    return Padding(
      padding: EdgeInsets.only(top: heading ? 8 : 0, bottom: heading ? 6 : 16),
      child: Semantics(
        header: heading,
        child: Text(
          text,
          textDirection: _urdu ? TextDirection.rtl : TextDirection.ltr,
          textAlign: TextAlign.start,
          locale: _urdu ? const Locale('ur') : const Locale('en'),
          style: TextStyle(
            color: heading ? p.accent : p.surfaceText,
            fontSize: size + (_urdu ? 2 : 0) + (heading ? 1 : 0),
            fontFamily: _urdu ? 'NotoNaskh' : null,
            fontWeight: heading ? FontWeight.w700 : FontWeight.w400,
            height: _urdu ? 1.9 : 1.6,
          ),
        ),
      ),
    );
  }
}
