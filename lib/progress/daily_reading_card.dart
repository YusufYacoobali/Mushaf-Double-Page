import 'package:flutter/material.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import 'quran_reminder.dart';

class DailyReadingCard extends StatelessWidget {
  const DailyReadingCard({
    super.key,
    required this.streak,
    this.compact = false,
    this.collapsed = false,
    this.onClose,
  });
  final int streak;
  final bool compact, collapsed;
  final VoidCallback? onClose;

  Widget _quote({bool short = false}) => Text(
    quranRecitationHadith,
    style: TextStyle(
      color: const Color(0xFFFFFCF2),
      fontFamily: 'Lora',
      fontFamilyFallback: const ['Inter'],
      fontSize: compact ? (short ? 17 : 19) : 29,
      height: 1.5,
      fontWeight: FontWeight.w500,
      fontVariations: const [FontVariation('wght', 500)],
      letterSpacing: 0,
    ),
  );
  Widget get _attribution => Text(
    quranRecitationHadithAttribution,
    style: TextStyle(
      color: AppPalette.champagne,
      fontSize: compact ? 14 : 15,
      fontWeight: FontWeight.w500,
      height: 1.45,
    ),
  );
  Widget get _dismiss => IconButton(
    tooltip: 'Dismiss welcome',
    style: IconButton.styleFrom(
      minimumSize: const Size(44, 44),
      backgroundColor: Colors.white.withValues(alpha: .1),
      tapTargetSize: MaterialTapTargetSize.padded,
    ),
    onPressed: onClose,
    icon: const Icon(Icons.close_rounded, color: Color(0xfffff8e9), size: 20),
  );

  void _open(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      elevation: 0,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: AppMotion.style(context),
      builder: (ctx) => DailyReadingCard(
        compact: true,
        streak: streak,
        onClose: () => Navigator.pop(ctx),
      ),
    );
    // The route owns the expanded reminder even after the reader timer fires.
    onClose?.call();
  }

  Widget _reading() => Material(
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: Color(0xffb69b68)),
      borderRadius: onClose == null
          ? BorderRadius.circular(25)
          : const BorderRadius.vertical(top: Radius.circular(25)),
    ),
    clipBehavior: Clip.antiAlias,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xff0e332d), AppPalette.evergreen],
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: onClose != null,
        minimum: EdgeInsets.fromLTRB(22, onClose == null ? 18 : 12, 20, 22),
        child: LayoutBuilder(
          builder: (context, box) {
            final short = box.maxHeight < 160;
            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _quote(short: short),
                const SizedBox(height: 12),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SizedBox(
                    width: 54,
                    child: Divider(color: Color(0xffb69b68), height: 1),
                  ),
                ),
                const SizedBox(height: 10),
                _attribution,
              ],
            );
            // Journey already scrolls as one page. Only the bounded reminder
            // needs an independent scroll area to keep dismissal reachable.
            final text = box.hasBoundedHeight
                ? SingleChildScrollView(child: content)
                : content;
            // A very short viewport keeps the close control beside, never
            // over, the entire scrollable passage and its source.
            if (short) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: text),
                  if (onClose != null) _dismiss,
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.menu_book_rounded,
                      color: AppPalette.champagne,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Daily reminder',
                        textScaler: MediaQuery.textScalerOf(
                          context,
                        ).clamp(maxScaleFactor: 1.4),
                        style: const TextStyle(
                          color: AppPalette.champagne,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (onClose != null) _dismiss,
                  ],
                ),
                SizedBox(height: onClose == null ? 14 : 6),
                Flexible(child: text),
              ],
            );
          },
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => collapsed
      ? Material(
          color: AppPalette.evergreen,
          elevation: 2,
          shadowColor: const Color(0x55203932),
          shape: const StadiumBorder(
            side: BorderSide(color: Color(0xffb69b68)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xfffffbef),
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: () => _open(context),
                  icon: const Icon(
                    Icons.menu_book_rounded,
                    color: AppPalette.champagne,
                    size: 19,
                  ),
                  label: const Text(
                    'Daily reminder',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              _dismiss,
            ],
          ),
        )
      : compact
      ? _reading()
      : Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff23584d), Color(0xff132f2d)],
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: const Color(0xFFB69B68).withValues(alpha: .65),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x332B241D),
                  blurRadius: 26,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_outlined,
                        color: Color(0xFFE2C78D),
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          streak > 1
                              ? '$streak DAYS OF CONNECTION'
                              : 'READING STREAK',
                          style: const TextStyle(
                            color: Color(0xFFE2C78D),
                            fontSize: 10,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (onClose != null) _dismiss,
                    ],
                  ),
                  const SizedBox(height: 26),
                  _quote(),
                  const SizedBox(height: 12),
                  _attribution,
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            height: 5,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color:
                                  i < (streak == 0 ? 0 : (streak - 1) % 7 + 1)
                                  ? const Color(0xFFE2C78D)
                                  : const Color(0xff416159),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'One day at a time. Every return counts.',
                    style: TextStyle(color: AppPalette.champagne, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        );
}
