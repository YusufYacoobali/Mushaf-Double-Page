import 'package:flutter/material.dart';

import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_palette.dart';
import 'edition_comparison.dart';
import 'glass.dart';

enum EditionPreviewAction { selected, removed }

/// A bundled page sample. Installing files and switching the active copy
/// are separate steps so a failed switch never requires a second download.
class EditionPreview extends StatefulWidget {
  const EditionPreview({
    super.key,
    this.recovering = false,
    required this.edition,
    required this.current,
    required this.installed,
    required this.damaged,
    required this.select,
    required this.install,
    this.offer = false,
    this.compareWith,
    this.readingPage,
    this.checking = false,
    this.classicPage,
    this.savedPage,
  });

  final MushafEdition edition;
  final bool current, installed, damaged, offer, recovering;
  final String? compareWith;
  final int? readingPage;
  final bool checking;
  final int? classicPage, savedPage;
  final Future<void> Function(bool) select;
  final Future<void> Function(MushafProgressCallback) install;

  @override
  State<EditionPreview> createState() => _EditionPreviewState();
}

class _EditionPreviewState extends State<EditionPreview> {
  MushafDownloadProgress? _progress;
  String? _error;
  bool _cancelling = false;
  bool _resume = true;
  bool _installedHere = false;
  bool get _installed => widget.installed || _installedHere;
  bool get _damaged => widget.damaged && !_installed;
  bool _confirmRemove = false;

  Future<void> _use() async {
    if (_progress != null) return;
    setState(() {
      _error = null;
      _progress = const MushafDownloadProgress('Checking local Mushaf');
    });
    try {
      if (!_installed) {
        await widget.install((progress) {
          if (mounted) setState(() => _progress = progress);
        });
        _installedHere = true;
      }
      if (!mounted || _cancelling) return;
      await widget.select(widget.savedPage != null && _resume);
      if (mounted) Navigator.pop(context, EditionPreviewAction.selected);
    } catch (_) {
      if (mounted && !_cancelling) {
        setState(
          () => _error = _installed
              ? "Your copy is downloaded. We couldn’t open it. Try again."
              : "Couldn't download this Mushaf. Check your connection and free space, then try again.",
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _progress = null;
          _cancelling = false;
        });
      }
    }
  }

  Future<void> _remove() async {
    if (_progress != null || widget.current || (!_installed && !_damaged)) {
      return;
    }
    final edition = widget.edition;
    setState(() {
      _confirmRemove = false;
      _error = null;
      _progress = const MushafDownloadProgress('Removing download');
    });
    try {
      await StorageManager.removeMushafDownload(edition.id);
      if (mounted) Navigator.pop(context, EditionPreviewAction.removed);
    } catch (_) {
      if (mounted) {
        setState(() {
          _progress = null;
          _error =
              "Couldn't remove this download. Make sure another Mushaf is in use and try again.";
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

  Future<void> _compare(AppPalette p) async {
    final next = await Navigator.of(context).push<MushafEdition>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: p.toThemeData(),
          child: EditionComparison(
            edition: widget.edition,
            current: widget.compareWith,
          ),
        ),
      ),
    );
    if (mounted &&
        next != null &&
        next != widget.edition &&
        ModalRoute.isCurrentOf(context) == true) {
      Navigator.pop(context, next);
    }
  }

  final _sample = GlobalKey();
  final _zoom = TransformationController();
  Size? _screen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    if (size != _screen) _zoom.value = Matrix4.identity();
    _screen = size;
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  // Offer the same close inspection to readers who cannot pinch. Keep
  // the actual scan unobstructed and use the same pan limits for both.
  void _toggleZoom() {
    final viewport = _sample.currentContext?.size;
    if (viewport == null) return;
    if (_zoom.value.getMaxScaleOnAxis() > 1.001) {
      _zoom.value = Matrix4.identity();
      return;
    }
    final center = viewport.center(Offset.zero);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(-center.dx, -center.dy, 0, 1)
      ..scaleByDouble(2, 2, 1, 1);
  }

  Widget _notice(String message, AppPalette p, {bool error = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      liveRegion: error,
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          letterSpacing: 0,
          height: 1.42,
          color: error ? Theme.of(context).colorScheme.error : p.surfaceMuted,
        ),
      ),
    ),
  );

  Widget _removePrompt(AppPalette p) {
    final scheme = Theme.of(context).colorScheme;
    final edition = widget.edition;
    return Dialog(
      backgroundColor: p.surfaceRaised,
      constraints: const BoxConstraints(maxWidth: 430),
      insetPadding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Remove download?',
                style: AppPalette.heading(24, color: p.surfaceText),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    edition.preview,
                    width: 44,
                    height: 62,
                    cacheWidth: 140,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    edition.title,
                    style: TextStyle(
                      color: p.surfaceText,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              edition.legacy
                  ? 'Madani Classic is no longer available to download. Your bookmarks, reading progress and audio will stay on this device.'
                  : 'Only the page files will be removed. Your bookmarks, reading progress and audio will stay. You can download the pages again.',
              style: TextStyle(
                color: p.surfaceText,
                height: 1.52,
                fontSize: 14.5,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: p.surfaceText,
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () => setState(() => _confirmRemove = false),
                    child: const Text('Keep'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    ),
                    onPressed: _remove,
                    child: const Text('Remove'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _upgrade(int original, AppPalette p) {
    final edition = widget.edition;
    final clamped = original.clamp(edition.firstAyahPage, edition.lastAyahPage);
    final classic = edition.printedNumber(clamped);
    final saved = widget.savedPage;
    final cover = original != clamped;
    if (saved == null) {
      return _notice(
        cover
            ? 'Classic covers and end pages have no equivalent. You’ll open page $classic. Your bookmarks stay saved.'
            : 'Continue from Classic page $classic. Your Quran bookmarks carry over to 1441H.',
        p,
      );
    }
    // Both options represent persistent positions. Do not make the user infer
    // which page will be replaced by turning off a switch.
    Widget choice(bool resume, String label) => RadioListTile<bool>(
      value: resume,
      visualDensity: const VisualDensity(vertical: -1),
      activeColor: p.accent,
      selected: resume == _resume,
      selectedTileColor: p.accent.withValues(alpha: .09),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        label,
        style: TextStyle(
          color: resume == _resume ? p.accent : p.surfaceText,
          fontSize: 14.5,
          letterSpacing: 0,
          height: 1.3,
          fontWeight: resume == _resume ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
    );
    return RadioGroup<bool>(
      groupValue: _resume,
      onChanged: (value) {
        if (value != null) setState(() => _resume = value);
      },
      child: Column(
        children: [
          choice(true, 'Resume 1441H on page ${edition.printedNumber(saved)}'),
          choice(
            false,
            cover
                ? 'Use the nearest Quran page · $classic'
                : 'Continue from Classic page $classic',
          ),
          const SizedBox(height: 6),
          _notice(
            _resume
                ? 'Both positions and Quran bookmarks stay saved.'
                : 'This replaces your saved 1441H position with page $classic. Your Classic copy stays unchanged.',
            p,
          ),
        ],
      ),
    );
  }

  Widget _status(AppPalette p) {
    if (!widget.current || widget.recovering) {
      return _notice('Downloaded · Ready to read offline', p);
    }
    final page = widget.readingPage;
    final edition = widget.edition;
    final numbered =
        page != null &&
        page >= edition.firstAyahPage &&
        page <= edition.lastAyahPage;
    return _notice(
      numbered
          ? 'Sample only · You’re reading page ${edition.printedNumber(page)}'
          : 'Your current Mushaf · Available offline',
      p,
    );
  }

  Widget _actions(AppPalette p) {
    final edition = widget.edition;
    final progress = _progress;
    final ink = p.accent;
    final canChoose =
        !edition.legacy && (!widget.current || _damaged || widget.recovering);
    final removable =
        !widget.offer && (_installed || _damaged) && !widget.current;
    final close = TextButton(
      style: TextButton.styleFrom(foregroundColor: p.surfaceText),
      onPressed: () => Navigator.pop(context),
      child: Text(
        widget.offer
            ? 'Keep reading offline'
            : widget.current && !_damaged && !widget.recovering
            ? 'Close'
            : 'Cancel',
        textAlign: TextAlign.center,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (progress != null) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(
              _cancelling ? 'Cancelling…' : progress.message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: p.surfaceText,
              ),
            ),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: progress.value?.clamp(0.0, 1.0),
            color: ink,
            backgroundColor: p.accentSoft,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 8),
          if (progress.cancel != null)
            TextButton(
              onPressed: _cancelling ? null : _cancel,
              child: const Text('Cancel download'),
            ),
        ] else ...[
          if (!edition.legacy && !widget.offer && !_damaged)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: ink,
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => _compare(p),
              icon: const Icon(Icons.compare_rounded, size: 20),
              label: const Text(
                'Compare editions',
                textAlign: TextAlign.center,
              ),
            )
          else
            const SizedBox(height: 10),
          if (_error != null) _notice(_error!, p, error: true),
          if (widget.classicPage case final int original) _upgrade(original, p),
          if (_installed && !widget.offer && widget.classicPage == null)
            _status(p),
          if (_damaged && !edition.legacy)
            _notice(
              'Only page files are replaced. Your bookmarks and reading progress stay saved.',
              p,
            ),
          if (!_installed && canChoose)
            _notice(
              'Needs about ${edition.installationMB} MB of free space.',
              p,
            ),
          if (canChoose)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: ink,
                foregroundColor: p.onAccent,
                minimumSize: const Size(48, 50),
              ),
              onPressed: widget.checking ? null : _use,
              child: Text(
                _damaged
                    ? 'Repair · ${edition.downloadSize}'
                    : _installed
                    ? 'Use this Mushaf'
                    : 'Download and use · ${edition.downloadSize}',
                textAlign: TextAlign.center,
              ),
            ),
          if (removable)
            Wrap(
              alignment: WrapAlignment.spaceAround,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () => setState(() => _confirmRemove = true),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Remove download'),
                ),
                close,
              ],
            )
          else
            close,
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.edition;
    final palette = AppPalette.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 540 && size.width > size.height;
    final title = Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              edition.title,
              style: AppPalette.heading(
                wide ? 22 : 20,
                color: palette.surfaceText,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        ValueListenableBuilder<Matrix4>(
          valueListenable: _zoom,
          builder: (_, matrix, _) {
            final enlarged = matrix.getMaxScaleOnAxis() > 1.001;
            return IconButton.filledTonal(
              style: IconButton.styleFrom(
                foregroundColor: palette.accent,
                backgroundColor: palette.accentSoft,
              ),
              onPressed: _toggleZoom,
              tooltip: enlarged ? 'Reset sample zoom' : 'Zoom sample',
              icon: Icon(
                enlarged ? Icons.zoom_out_map_rounded : Icons.zoom_in_rounded,
              ),
            );
          },
        ),
      ],
    );
    final preview = Center(
      child: AspectRatio(
        aspectRatio: edition.aspectRatio,
        child: InteractiveViewer(
          key: _sample,
          transformationController: _zoom,
          maxScale: 5,
          child: Image.asset(
            edition.preview,
            fit: BoxFit.contain,
            semanticLabel: 'Sample page. Pinch to zoom.',
          ),
        ),
      ),
    );
    final actions = _actions(palette);
    final compact = widget.classicPage != null || _damaged || _error != null;
    final sampleHeight = (size.height * (compact ? .33 : .45)).clamp(
      140.0,
      510.0,
    );
    return PopScope(
      canPop: _progress == null && !_confirmRemove,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _confirmRemove) setState(() => _confirmRemove = false);
      },
      child: _confirmRemove
          ? _removePrompt(palette)
          : Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              backgroundColor: Colors.transparent,
              constraints: BoxConstraints(
                maxWidth: wide ? 740 : 440,
                maxHeight: 870,
              ),
              elevation: 0,
              child: GlassPanel(
                floating: true,
                radius: 30,
                child: Material(
                  color: palette.surfaceRaised.withValues(alpha: .94),
                  child: wide
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 24, 12),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: SizedBox.expand(child: preview),
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                flex: 6,
                                child: SingleChildScrollView(
                                  child: Column(children: [title, actions]),
                                ),
                              ),
                            ],
                          ),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              title,
                              const SizedBox(height: 14),
                              SizedBox(height: sampleHeight, child: preview),
                              const SizedBox(height: 8),
                              actions,
                            ],
                          ),
                        ),
                ),
              ),
            ),
    );
  }
}
