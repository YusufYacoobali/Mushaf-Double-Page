import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';

class MushafPicker extends StatefulWidget {
  const MushafPicker({
    super.key,
    required this.selected,
    this.readerMushaf,
    this.readerPage,
  });

  final String selected;
  final String? readerMushaf;
  final int? readerPage;

  @override
  State<MushafPicker> createState() => _MushafPickerState();
}

class _MushafPickerState extends State<MushafPicker> {
  final _installed = <String>{};

  @override
  void initState() {
    super.initState();
    _checkDownloads();
  }

  Future<void> _checkDownloads() async {
    final installed = <String>{};
    for (final edition in MushafEdition.all) {
      if (!mounted) return;
      try {
        if (await StorageManager.isMushafUpToDate(
              edition.id,
              edition.version,
            ) &&
            await StorageManager.isMushafAvailable(edition.id)) {
          installed.add(edition.id);
        }
      } catch (_) {
        // The installer checks again when the reader confirms their choice.
      }
    }
    if (mounted) setState(() => _installed.addAll(installed));
  }

  Future<void> _preview(MushafEdition edition) async {
    final selected = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (_) => _PreviewDialog(
        edition: edition,
        current: edition.id == widget.selected,
        installed: _installed.contains(edition.id),
        select: () => StorageManager.selectMushaf(
          edition.id,
          source: widget.readerMushaf,
          page: widget.readerPage,
        ),
      ),
    );
    if (mounted && selected == true) Navigator.pop(context, edition.id);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return AdaptiveSurface(
      child: Scaffold(
        backgroundColor: palette.scaffold,
        appBar: AppBar(
          backgroundColor: palette.scaffold,
          foregroundColor: palette.text,
          centerTitle: false,
          title: const Text(
            'Pick Mushaf',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth - 32;
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = ((width + 12) / (148 * scale.clamp(1, 1.8)))
                .floor()
                .clamp(1, 4);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                for (final madani in [false, true]) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 12),
                    child: Text(
                      madani ? 'Madani' : 'Indo-Pak',
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ..._rows(madani, columns, palette),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Iterable<Widget> _rows(bool madani, int columns, AppPalette palette) sync* {
    final editions = MushafEdition.all
        .where((e) => e.isMadani == madani)
        .toList();
    for (var start = 0; start < editions.length; start += columns) {
      yield Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < columns; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: start + i < editions.length
                      ? _card(editions[start + i], palette)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
  }

  Widget _card(MushafEdition edition, AppPalette palette) {
    final selected = edition.id == widget.selected;
    final saved = _installed.contains(edition.id);
    final status = selected
        ? 'In use'
        : saved
        ? 'Downloaded'
        : edition.downloadSize;
    final icon = selected
        ? Icons.check_circle_rounded
        : saved
        ? Icons.offline_pin_outlined
        : Icons.download_rounded;
    final color = selected ? palette.accent : palette.surfaceMuted;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: palette.surfaceRaised,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? palette.accent : palette.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          key: ValueKey('mushaf-${edition.id}'),
          onTap: () => _preview(edition),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: AspectRatio(
                    aspectRatio: 1.04,
                    child: Image.asset(
                      edition.preview,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      excludeFromSemantics: true,
                      cacheWidth: 540,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  edition.name,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: palette.surfaceText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${edition.lines} lines',
                  style: TextStyle(color: palette.surfaceMuted, fontSize: 13),
                ),
                const Spacer(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(icon, color: color, size: 17),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        status,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewDialog extends StatefulWidget {
  const _PreviewDialog({
    required this.edition,
    required this.current,
    required this.installed,
    required this.select,
  });

  final MushafEdition edition;
  final bool current, installed;
  final Future<void> Function() select;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  MushafDownloadProgress? _progress;
  bool _failed = false;
  bool _cancelling = false;

  Future<void> _use() async {
    if (_progress != null) return;
    final edition = widget.edition;
    setState(() {
      _failed = false;
      _progress = const MushafDownloadProgress('Checking local Mushaf');
    });
    try {
      await StorageManager.ensureMushafDownloaded(
        edition.id,
        edition.version,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (!mounted || _cancelling) return;
      await widget.select();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted && !_cancelling) setState(() => _failed = true);
    } finally {
      if (mounted) {
        setState(() {
          _progress = null;
          _cancelling = false;
        });
      }
    }
  }

  Future<void> _cancel() async {
    final cancel = _progress?.cancel;
    if (cancel == null || _cancelling) return;
    setState(() => _cancelling = true);
    try {
      await cancel();
    } catch (_) {
      // Completion may race the cancellation. Never change the active edition.
    }
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.edition;
    final palette = AppPalette.of(context);
    final progress = _progress;
    return PopScope(
      canPop: progress == null,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        backgroundColor: palette.surfaceRaised,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  edition.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.surfaceText,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: (MediaQuery.sizeOf(context).height * .52).clamp(
                    150,
                    540,
                  ),
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Image.asset(
                      edition.preview,
                      fit: BoxFit.contain,
                      semanticLabel: 'Page preview',
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (!edition.hasAyahRegions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Ayah highlighting isn’t available for this edition.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.surfaceMuted,
                      ),
                    ),
                  ),
                if (progress != null) ...[
                  Text(
                    _cancelling ? 'Cancelling…' : progress.message,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: progress.value,
                    color: palette.accent,
                  ),
                  if (progress.cancel != null)
                    TextButton(
                      onPressed: _cancelling ? null : _cancel,
                      child: const Text('Cancel download'),
                    ),
                ] else ...[
                  if (_failed)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Couldn’t open this Mushaf. Check your connection and free space, then try again.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (!widget.current)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: palette.onAccent,
                      ),
                      onPressed: _use,
                      child: Text(
                        widget.installed
                            ? 'Use this Mushaf'
                            : 'Download and use · ${edition.downloadSize}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(widget.current ? 'Close' : 'Cancel'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
