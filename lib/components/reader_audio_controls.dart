import 'package:flutter/material.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';

class ReaderAudioSelection {
  const ReaderAudioSelection({
    required this.reference,
    required this.bookmarked,
    required this.onBookmark,
    required this.onTranslate,
    this.onPlaySelected,
    this.onPractice,
    this.onReflect,
    this.onTools,
    this.onClear,
  });
  final String reference;
  final bool bookmarked;
  final VoidCallback onBookmark, onTranslate;
  final VoidCallback? onPlaySelected, onPractice, onReflect, onTools, onClear;
}

/// Compact playback controls that belong to the reader dock in either layout.
class ReaderAudioControls extends StatelessWidget {
  const ReaderAudioControls({
    super.key,
    required this.portrait,
    required this.palette,
    required this.title,
    required this.reference,
    required this.subtitle,
    required this.playing,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
    required this.onSettings,
    required this.onStop,
    this.playbackActive = true,
    this.paused = false,
    this.preparingLabel,
    this.selection,
  });
  final bool portrait, playing, playbackActive, paused;
  final String? preparingLabel;
  final AppPalette palette;
  final String title, reference, subtitle;
  final VoidCallback onPrevious, onPlayPause, onNext, onSettings;
  final VoidCallback? onStop;
  final ReaderAudioSelection? selection;

  Color get _ink => palette.readerActionInk;

  Widget _button(
    String label,
    IconData icon,
    VoidCallback? onTap, {
    bool primary = false,
  }) => PressMotion(
    enabled: onTap != null,
    child: SizedBox(
      width: 44,
      height: portrait ? 42 : 45,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: primary ? AppPalette.champagne : Colors.transparent,
        ),
        icon: Icon(
          icon,
          size: primary ? 27 : 22,
          color: primary
              ? AppPalette.evergreen
              : onTap == null
              ? _ink.withValues(alpha: .38)
              : _ink,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final selected = selection;
    final clear = playbackActive ? null : selected?.onClear;
    Widget clearSelection() => Tooltip(
      message: 'Clear selection',
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: clear,
        child: SizedBox(
          height: portrait ? 42 : 44,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    reference,
                    style: TextStyle(
                      color: _ink,
                      fontSize: portrait ? 15 : 12.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontVariations: const [FontVariation('wght', 620)],
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.cancel_rounded,
                    size: portrait ? 18 : 15,
                    color: AppPalette.champagne,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final buttons = [
      if (!playbackActive && selected?.onTools != null)
        _button('Study tools', Icons.grid_view_rounded, selected!.onTools)
      else
        _button(
          'Previous ayah',
          Icons.skip_previous_rounded,
          playbackActive ? onPrevious : null,
        ),
      _button(
        preparingLabel ??
            (playing
                ? 'Pause'
                : paused
                ? 'Resume'
                : playbackActive
                ? 'Play'
                : 'Play ayah'),
        preparingLabel != null
            ? Icons.hourglass_empty_rounded
            : playing
            ? Icons.pause_rounded
            : Icons.play_arrow_rounded,
        preparingLabel == null ? onPlayPause : null,
        primary: true,
      ),
      if (!playbackActive && selected?.onPractice != null)
        _button(
          'Practise this ayah',
          Icons.auto_stories_outlined,
          selected!.onPractice,
        )
      else
        _button(
          'Next ayah',
          Icons.skip_next_rounded,
          playbackActive ? onNext : null,
        ),
      if (!playbackActive && selected?.onReflect != null)
        _button('Write a reflection', Icons.draw_outlined, selected!.onReflect)
      else
        _button(
          'Stop audio',
          Icons.stop_rounded,
          playbackActive ? onStop : null,
        ),
      if (selected == null)
        _button('Audio settings', Icons.tune_rounded, onSettings)
      else ...[
        _button(
          selected.bookmarked ? 'Remove ayah bookmark' : 'Save ayah',
          selected.bookmarked
              ? Icons.bookmark_rounded
              : Icons.bookmark_border_rounded,
          selected.onBookmark,
        ),
        _button(
          'Translate ayah',
          Icons.translate_rounded,
          selected.onTranslate,
        ),
      ],
    ];
    if (!portrait) {
      return SizedBox(
        width: 52,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected?.onPlaySelected != null)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Selected',
                  style: TextStyle(color: _ink, fontSize: 10),
                ),
              ),
            if (clear != null)
              clearSelection()
            else
              InkWell(
                onTap: selected?.onPlaySelected ?? onSettings,
                borderRadius: BorderRadius.circular(12),
                child: Tooltip(
                  message: selected?.onPlaySelected != null
                      ? 'Play selected ayah'
                      : '$title\n$subtitle${selected == null ? '' : '\nAyah actions: ${selected.reference}'}',
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        selected?.reference ?? reference,
                        style: TextStyle(
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Divider(
              height: 12,
              indent: 12,
              endIndent: 12,
              color: _ink.withValues(alpha: .3),
            ),
            ...buttons,
            const SizedBox(height: 8),
          ],
        ),
      );
    }
    return SizedBox(
      height: 50,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 7, 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Allow a full-sized touch target wherever the verse reference fits.
            final available = constraints.maxWidth;
            final buttonWidth =
                ((available - (clear == null ? 96 : 78)) / buttons.length)
                    .clamp(36.0, clear == null ? 44.0 : 50.0)
                    .clamp(
                      0.0,
                      (available - 50).clamp(0.0, double.infinity) /
                          buttons.length,
                    );
            final large = MediaQuery.textScalerOf(context).scale(12) > 14;
            return Row(
              children: [
                Expanded(
                  child: clear != null
                      ? clearSelection()
                      : Tooltip(
                          message: selected?.onPlaySelected != null
                              ? 'Play selected ayah'
                              : '$title\n$subtitle${selected == null ? '' : '\nAyah actions: ${selected.reference}'}',
                          child: InkWell(
                            onTap: selected?.onPlaySelected ?? onSettings,
                            borderRadius: BorderRadius.circular(12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (large)
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        selected?.reference ?? reference,
                                        semanticsLabel: '$title, $subtitle',
                                        style: TextStyle(
                                          color: _ink,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                else ...[
                                  Text(
                                    !playbackActive && available < 400
                                        ? reference
                                        : title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.readerActionDetail,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                ),
                VerticalDivider(
                  width: 8,
                  indent: 8,
                  endIndent: 8,
                  color: _ink.withValues(alpha: .3),
                ),
                for (final button in buttons)
                  SizedBox(width: buttonWidth, child: button),
              ],
            );
          },
        ),
      ),
    );
  }
}
