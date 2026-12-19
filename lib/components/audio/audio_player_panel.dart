part of '../audio_modal.dart';

String _repeatLabel(AudioPlaybackPlan plan) {
  if (plan.repeatCount == 1) return 'Once';
  final count = plan.repeatCount == null ? '∞' : '${plan.repeatCount}×';
  if (plan.repeatMode == AudioRepeatMode.ayah) return '$count per ayah';
  return plan.repeatCount == null
      ? 'Continuous loop'
      : '${plan.repeatCount} passes';
}

const _cream = Color(0xfffffbf2);
const _pale = Color(0xffe4eee9);

ButtonStyle _playStyle() => FilledButton.styleFrom(
  foregroundColor: _jade,
  backgroundColor: _cream,
  disabledForegroundColor: Colors.white,
  disabledBackgroundColor: Colors.white24,
  minimumSize: const Size(48, 50),
  iconSize: 24,
  textStyle: const TextStyle(
    fontFamily: 'Inter',
    fontSize: 16,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
  ),
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
);

String _repeatProgress(QuranAudioController controller) {
  final plan = controller.plan!;
  if (controller.currentOccurrence?.item != controller.currentItem) return '';
  final number = controller.currentRepeat ?? 1;
  final total = plan.repeatCount;
  final label = plan.repeatMode == AudioRepeatMode.range ? 'Pass' : 'Play';
  if (total == null) return ' · Loop $number';
  return total == 1 ? '' : ' · $label $number of $total';
}

bool _atLastAyah(QuranAudioController c) {
  final item = c.currentItem;
  final plan = c.plan;
  if (item == null || plan == null) return false;
  if (item.isIntroduction) return false;
  final last = plan.effectiveSurahs.last;
  final end = plan.sourceMode == AudioSourceMode.playlist
      ? quranAyahCounts[last - 1]
      : plan.effectiveToAyah;
  return item.surah == last && item.ayah == end;
}

bool _hasNext(QuranAudioController c) {
  final plan = c.plan;
  if (plan == null || c.currentItem == null) return false;
  return !_atLastAyah(c) ||
      (plan.repeatMode == AudioRepeatMode.range &&
          (plan.infiniteRepeat ||
              (c.currentRepeat ?? 1) < plan.visibleRepeatCount));
}

/// Transport always controls the live recording, even during draft edits.
class _Transport extends StatelessWidget {
  const _Transport(this.controller, {this.navigation = true, this.onReplace});
  final QuranAudioController controller;
  final bool navigation;
  final VoidCallback? onReplace;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final preparing = c.preparing && !c.paused;
    final failed = c.phase == QuranPlaybackPhase.failed;
    final label = onReplace != null
        ? 'Play selection'
        : preparing
        ? c.statusLabel
        : failed
        ? 'Retry'
        : c.paused
        ? 'Resume'
        : 'Pause';
    final primary = FilledButton.icon(
      onPressed:
          onReplace ??
          (preparing
              ? null
              : failed
              ? c.retry
              : c.togglePlayPause),
      style: _playStyle(),
      icon: Icon(
        onReplace != null
            ? Icons.play_arrow_rounded
            : preparing
            ? Icons.hourglass_empty_rounded
            : failed
            ? Icons.refresh_rounded
            : c.paused
            ? Icons.play_arrow_rounded
            : Icons.pause_rounded,
      ),
      label: Text(label, textAlign: TextAlign.center),
    );
    final stop = OutlinedButton(
      onPressed: c.stop,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: navigation ? null : _jade,
        side: const BorderSide(color: Colors.white54),
        minimumSize: const Size(58, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      child: const Text('Stop'),
    );
    final extra = navigation && !preparing && !failed && c.currentItem != null;
    final replay = IconButton(
      tooltip: c.isIntroduction ? 'Restart Bismillah' : 'Restart ayah',
      color: _cream,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: .09),
      ),
      onPressed: () => c.seek(Duration.zero),
      icon: const Icon(Icons.replay_rounded),
    );
    final next = IconButton(
      tooltip: _atLastAyah(c) ? 'Next pass' : 'Next ayah',
      color: _cream,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: .09),
      ),
      onPressed: c.seekNext,
      icon: const Icon(Icons.skip_next_rounded),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide =
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(298);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (extra && wide) ...[replay, const SizedBox(width: 6)],
                Expanded(child: primary),
                if (extra && wide && _hasNext(c)) ...[
                  const SizedBox(width: 6),
                  next,
                ],
                const SizedBox(width: 8),
                stop,
              ],
            ),
            if (extra && !wide)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [replay, if (_hasNext(c)) next],
              ),
          ],
        );
      },
    );
  }
}

class _PlayerPanel extends StatelessWidget {
  const _PlayerPanel({
    required this.controller,
    required this.selection,
    required this.onRestore,
    required this.onChooseReciter,
  });
  final QuranAudioController controller;
  final AudioPlaybackPlan selection;
  final ValueChanged<AudioPlaybackPlan> onRestore;
  final VoidCallback onChooseReciter;

  String _summary(AudioPlaybackPlan selection) {
    final count = selection.uniqueAyahCount;
    final plays = selection.repeatCount;
    if (count == 1) {
      return '1 ayah · ${plays == null ? 'Continuous' : '$plays×'}';
    }
    if (plays == null && selection.repeatMode == AudioRepeatMode.ayah) {
      return 'Each ayah loops until you tap Next';
    }
    if (plays == null) return '$count ayahs · Continuous loop';
    if (plays == 1) return '$count ayahs · Play once';
    if (count <= 4 && selection.sourceMode == AudioSourceMode.range) {
      final each = selection.repeatMode == AudioRepeatMode.ayah;
      final order = [
        for (int n = selection.fromAyah; n <= selection.toAyah; n++)
          each ? '$n\u00a0×$plays' : '$n',
      ].join(' → ');
      return each ? order : '$order · $plays passes';
    }
    return '$count ayahs · ${_repeatLabel(selection)}';
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final c = controller;
      final active = c.plan;
      final same = active != null && AudioLibrary.same(selection, active);
      final live = c.hasActivePlayback;
      final edited = live && !same;
      final item = c.currentItem;
      final showIndex =
          live &&
          item != null &&
          !item.isIntroduction &&
          c.currentOccurrence?.item == item &&
          c.totalItems > 1;
      final separateIndex =
          MediaQuery.textScalerOf(context).scale(13) > 16 || c.totalItems > 999;
      final position = showIndex
          ? Text(
              '${c.currentIndex! + 1} of ${c.totalItems} ayahs',
              semanticsLabel: 'Ayah ${c.currentIndex! + 1} of ${c.totalItems}',
              style: const TextStyle(color: _pale, fontSize: 13),
            )
          : null;
      final download = c.downloadState;
      final failed = c.phase == QuranPlaybackPhase.failed;
      final showDownload =
          (same || live || download.active) && download.message.isNotEmpty;
      final offline = showDownload
          ? download.message
                .replaceFirst(
                  'Selection available offline',
                  edited
                      ? 'Current audio available offline'
                      : 'Selection available offline',
                )
                .replaceFirst(
                  '· 1 recording(s) unavailable',
                  '· 1 recording unavailable',
                )
                .replaceFirst(
                  'recording(s) unavailable',
                  'recordings unavailable',
                )
          : 'Playback saves audio for offline use.';
      // Changing reciter after an error edits the draft. Retry would still
      // use the failed recording. Make the pending replacement explicit.
      final replace = failed && edited;
      final status = replace
          ? selection.reciter.name
          : live && item != null
          ? item.label
          : _summary(live ? active! : selection);
      final error = c.error;
      final problem =
          item != null && error != null && error.startsWith('${item.label}: ')
          ? error.substring(item.label.length + 2)
          : error ?? 'Unable to play this recording';
      final info = replace
          ? 'Replaces the unavailable audio by ${active!.reciter.name}.'
          : failed
          ? problem
          : live && item != null
          ? '${c.statusLabel} · ${active!.reciter.name}${_repeatProgress(c)}'
          : null;
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            colors: [Color(0xff0c352f), _jade],
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  failed && !replace
                      ? Icons.error_outline_rounded
                      : live
                      ? Icons.graphic_eq_rounded
                      : Icons.headphones_rounded,
                  color: _gold,
                  size: 23,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    status,
                    style: const TextStyle(
                      color: _cream,
                      fontSize: 17,
                      height: 1.32,
                      fontWeight: FontWeight.w600,
                      fontVariations: [FontVariation('wght', 600)],
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (position != null && !failed && !separateIndex)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: position,
                  ),
              ],
            ),
            if (position != null && !failed && separateIndex) position,
            if (info != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  info,
                  style: TextStyle(
                    color: failed ? _pale : _gold,
                    height: 1.38,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            if (failed && !replace)
              Wrap(
                alignment: WrapAlignment.spaceAround,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: _gold),
                    onPressed: onChooseReciter,
                    child: const Text('Change reciter'),
                  ),
                  if (_hasNext(c))
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: _gold),
                      onPressed: c.seekNext,
                      child: Text(
                        c.isIntroduction
                            ? 'Continue without Bismillah'
                            : _atLastAyah(c)
                            ? 'Next pass'
                            : 'Skip ayah',
                      ),
                    ),
                ],
              ),
            if (c.introductionNotice case final notice? when live)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(notice, style: const TextStyle(color: _pale)),
              ),
            if (!failed || replace) const SizedBox(height: 14),
            if (live)
              _Transport(
                c,
                onReplace: replace ? () => c.playPlan(selection) : null,
              )
            else
              FilledButton.icon(
                onPressed: () => c.playPlan(selection),
                style: _playStyle(),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play'),
              ),
            if (edited && active != null)
              Wrap(
                alignment: replace
                    ? WrapAlignment.center
                    : WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: _pale),
                    onPressed: () => onRestore(active),
                    child: const Text('Discard edits'),
                  ),
                  if (!replace)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: _gold),
                      onPressed: () => c.playPlan(selection),
                      icon: const Icon(Icons.play_arrow_rounded, size: 19),
                      label: const Text('Play selection'),
                    ),
                ],
              ),
            if (download.active || (!failed && !edited)) ...[
              if (!download.active) const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    offline.endsWith('available offline')
                        ? Icons.offline_pin_outlined
                        : Icons.download_rounded,
                    color: _gold,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    fit: download.active ? FlexFit.tight : FlexFit.loose,
                    child: Column(
                      crossAxisAlignment: download.active
                          ? CrossAxisAlignment.stretch
                          : CrossAxisAlignment.center,
                      children: [
                        Text(
                          offline,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: _pale,
                          ),
                        ),
                        if (download.active && download.progress != null) ...[
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: download.progress,
                            color: _gold,
                            backgroundColor: Colors.white24,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (c.offlineDownloading)
                    Tooltip(
                      message: 'Cancel saving offline',
                      child: TextButton(
                        onPressed: c.cancelDownload,
                        style: TextButton.styleFrom(foregroundColor: _gold),
                        child: const Text('Cancel'),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );
}
