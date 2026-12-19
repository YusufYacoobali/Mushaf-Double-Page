import 'package:flutter/material.dart';

import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/juz_quarters.dart';
import 'khatm_labels.dart';
import 'khatm_plan.dart';

/// Both entry points use the same explicit, inclusive confirmation.
Future<bool> confirmKhatmCheckpoint(
  BuildContext context,
  KhatmPlan plan,
  VerseReference verse,
) async {
  if (!plan.canMark(verse)) return false;
  final today = plan.remaining!;
  final next = plan.markThrough(verse);
  final added = next.readAyahs - plan.readAyahs;
  final result = next.complete
      ? 'This completes your personal Khatm.'
      : next.day != plan.day
      ? 'This completes day ${plan.day}. Day ${next.day} starts at ${verseRef(next.remaining!.first)}.'
      : 'Resume at ${verseRef(next.remaining!.first)}\n${ayahCount(next.remainingToday)} left today.';
  return await showDialog<bool>(
        context: context,
        animationStyle: AppMotion.style(context),
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: Text('Mark read through ${verseRef(verse)}?'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Personal Khatm · Day ${plan.day} of ${plan.days}',
                style: TextStyle(
                  color: Theme.of(dialog).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                added == 1
                    ? 'Only ${verseRef(verse)} will be marked as read.'
                    : 'Mark ${ayahCount(added)} from ${verseRef(today.first)} through ${verseRef(verse)} as read.',
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: AppPalette.of(dialog).accentSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bookmark_outline_rounded,
                      color: AppPalette.of(dialog).accent,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        result,
                        style: TextStyle(
                          color: AppPalette.of(dialog).accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Mark as read'),
            ),
          ],
        ),
      ) ??
      false;
}

/// A shortcut for an explicitly selected ayah. No progress is inferred from
/// opening the sheet, turning pages or reaching a marker.
class KhatmCheckpoint extends StatefulWidget {
  const KhatmCheckpoint({super.key, required this.verse});
  final VerseReference verse;

  @override
  State<KhatmCheckpoint> createState() => _KhatmCheckpointState();
}

class _KhatmCheckpointState extends State<KhatmCheckpoint> {
  late Future<KhatmPlan?> _plan = KhatmPlan.load();
  bool _busy = false;
  String? _status;

  @override
  void didUpdateWidget(KhatmCheckpoint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.verse != widget.verse) {
      _plan = KhatmPlan.load();
      _status = null;
    }
  }

  Future<void> _mark(KhatmPlan plan) async {
    if (_busy) return;
    final verse = widget.verse;
    setState(() => _busy = true);
    String? message;
    try {
      final accepted = await confirmKhatmCheckpoint(context, plan, verse);
      if (!mounted || verse != widget.verse || !accepted) return;
      final next = plan.markThrough(verse);
      if (!await KhatmPlan.replace(plan, next)) throw StateError('Save failed');
      message = next.complete
          ? 'Khatm complete'
          : 'Saved · Resume at ${verseRef(next.remaining!.first)}';
    } on StalePlan {
      message = 'Your plan changed. Review your progress and try again.';
    } catch (_) {
      message = 'Couldn’t save the checkpoint. Try again.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (verse == widget.verse && message != null) {
            _status = message;
            _plan = KhatmPlan.load();
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _plan,
    builder: (context, snapshot) {
      final plan = snapshot.data;
      final eligible =
          snapshot.connectionState == ConnectionState.done &&
          plan != null &&
          plan.canMark(widget.verse);
      if (!eligible && _status == null) return const SizedBox.shrink();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_status != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_status!, textAlign: TextAlign.center),
              ),
            ),
          if (eligible)
            TextButton.icon(
              icon: const Icon(Icons.bookmark_add_outlined),
              label: Text(
                'Mark read through ${verseRef(widget.verse)}',
                textAlign: TextAlign.center,
              ),
              onPressed: _busy ? null : () => _mark(plan),
            ),
        ],
      );
    },
  );
}
