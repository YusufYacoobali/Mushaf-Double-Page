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
      fontSize: compact ? (short ? 16 : 17) : 29,
      height: 1.4,
      fontWeight: FontWeight.w500,
      letterSpacing: -.25,
    ),
  );
  Widget get _attribution => Text(
    quranRecitationHadithAttribution,
    style: TextStyle(
      color: const Color(0xffefd39e),
      fontSize: compact ? 13 : 15,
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
      showDragHandle: true,
      backgroundColor: AppPalette.of(context).surface,
      sheetAnimationStyle: AppMotion.style(context),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: DailyReadingCard(
            compact: true,
            streak: streak,
            onClose: () => Navigator.pop(ctx),
          ),
        ),
      ),
    );
    // The route owns the expanded reminder even after the reader timer fires.
    onClose?.call();
  }

  @override
  Widget build(BuildContext context) => collapsed
      ? Material(
          color: const Color(0xff173f38),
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
                    color: Color(0xffefd39e),
                    size: 19,
                  ),
                  label: const Text(
                    'Daily reminder',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              _dismiss,
            ],
          ),
        )
      : Material(
          color: Colors.transparent,
          child: Container(
            padding: EdgeInsets.all(compact ? 18 : 28),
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
            child: compact
                ? Stack(
                    children: [
                      LayoutBuilder(
                        builder: (context, box) {
                          final quote = Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(
                                  right: onClose == null ? 0 : 52,
                                ),
                                child: _quote(short: box.maxHeight < 165),
                              ),
                              const SizedBox(height: 12),
                              _attribution,
                            ],
                          );
                          return box.hasBoundedHeight
                              ? SingleChildScrollView(child: quote)
                              : quote;
                        },
                      ),
                      if (onClose != null)
                        Positioned(top: 0, right: 0, child: _dismiss),
                    ],
                  )
                : SingleChildScrollView(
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
                                        i <
                                            (streak == 0
                                                ? 0
                                                : (streak - 1) % 7 + 1)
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
                          style: TextStyle(
                            color: Color(0xffefd39e),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        );
}
