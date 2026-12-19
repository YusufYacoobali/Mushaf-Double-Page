part of '../audio_modal.dart';

String _repeatLabel(AudioPlaybackPlan plan) {
  if (plan.repeatCount == 1) return 'Once';
  final count = plan.repeatCount == null ? '∞' : '${plan.repeatCount}×';
  if (plan.repeatMode == AudioRepeatMode.ayah) return '$count per ayah';
  return '$count together';
}

class _PlayerPanel extends StatelessWidget {
  const _PlayerPanel({
    required this.controller,
    required this.selection,
    required this.onRestore,
  });
  final QuranAudioController controller;
  final AudioPlaybackPlan selection;
  final ValueChanged<AudioPlaybackPlan> onRestore;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final active = controller.plan;
      final same = active != null && AudioLibrary.same(selection, active);
      final preparing = same && controller.preparing && !controller.paused;
      final playing = same && controller.playing;
      final resume = same && controller.paused;
      final failed = same && controller.phase == QuranPlaybackPhase.failed;
      final live = controller.hasActivePlayback;
      final edited = live && !same;
      final item = controller.currentItem;
      final download = controller.downloadState;
      final total = selection.uniqueAyahCount;
      final label = preparing
          ? controller.statusLabel
          : failed
          ? 'Retry'
          : playing
          ? 'Pause'
          : resume
          ? 'Resume'
          : edited
          ? 'Play selection'
          : 'Play';
      final p = AppPalette.of(context);
      final primary = FilledButton.icon(
        onPressed: preparing
            ? null
            : () {
                if (failed) {
                  controller.retry();
                } else if (playing || resume) {
                  controller.togglePlayPause();
                } else {
                  controller.playPlan(selection);
                }
              },
        style: FilledButton.styleFrom(
          foregroundColor: _jade,
          backgroundColor: const Color(0xFFFFFBF2),
          disabledForegroundColor: Colors.white,
          disabledBackgroundColor: Colors.white24,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        icon: Icon(
          preparing
              ? Icons.hourglass_empty_rounded
              : failed
              ? Icons.refresh_rounded
              : playing
              ? Icons.pause_rounded
              : Icons.play_arrow_rounded,
        ),
        label: Text(label, textAlign: TextAlign.center),
      );
      final stop = OutlinedButton.icon(
        onPressed: controller.stop,
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white54),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        icon: const Icon(Icons.stop_rounded, size: 20),
        label: const Text('Stop'),
      );
      final status = live && item != null
          ? '${item.label} · ${controller.statusLabel}'
          : '${total == 1 ? '1 ayah' : '$total ayahs'} · ${_repeatLabel(selection)}';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (controller.error != null) ...[
            Text(
              controller.error!,
              style: TextStyle(
                color: p.surfaceText,
                fontWeight: FontWeight.w600,
              ),
            ),
            Wrap(
              children: [
                if (edited)
                  TextButton(
                    onPressed: controller.retry,
                    child: const Text('Retry'),
                  ),
                TextButton(
                  onPressed: controller.seekNext,
                  child: Text(
                    controller.isIntroduction
                        ? 'Continue without Bismillah'
                        : 'Skip ayah',
                  ),
                ),
              ],
            ),
          ],
          if (controller.introductionNotice case final notice? when live)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(notice),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                colors: [Color(0xff132f2d), Color(0xff23584d)],
                end: Alignment.bottomRight,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.headphones_rounded,
                        color: _gold,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const CustomPaint(
                        size: Size(44, 24),
                        painter: _SoundBars(),
                      ),
                    ],
                  ),
                  if (edited && active != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => onRestore(active),
                        style: TextButton.styleFrom(foregroundColor: _gold),
                        child: const Text('Restore current audio'),
                      ),
                    )
                  else
                    const SizedBox(height: 10),
                  if (!live)
                    primary
                  else
                    LayoutBuilder(
                      builder: (context, box) =>
                          box.maxWidth <
                              MediaQuery.textScalerOf(context).scale(246)
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                primary,
                                const SizedBox(height: 6),
                                stop,
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(child: primary),
                                const SizedBox(width: 10),
                                stop,
                              ],
                            ),
                    ),
                  if (download.active) ...[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: download.progress,
                      color: _gold,
                      backgroundColor: Colors.white24,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ],
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      if (controller.offlineDownloading)
                        IconButton(
                          tooltip: 'Cancel saving offline',
                          onPressed: controller.cancelDownload,
                          icon: const Icon(
                            Icons.cancel_outlined,
                            color: _gold,
                            size: 20,
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            same &&
                                    download.message ==
                                        'Selection available offline'
                                ? Icons.offline_pin_outlined
                                : Icons.download_rounded,
                            color: _gold,
                            size: 16,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          (same || download.active) &&
                                  download.message.isNotEmpty
                              ? download.message
                              : 'Playback saves audio for offline use.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xffe8eee9),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _SoundBars extends CustomPainter {
  const _SoundBars();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _gold
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    const heights = [3, 6, 12, 7, 17, 9, 6, 12, 7, 5, 3];
    for (final (i, h) in heights.indexed) {
      final x = i * 4.0;
      canvas.drawLine(
        Offset(x, (size.height - h) / 2),
        Offset(x, (size.height + h) / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SoundBars oldDelegate) => false;
}
