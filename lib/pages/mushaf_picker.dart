import '../components/glass.dart';
import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/welcome_mushaf.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';

enum _Filter {
  all('All'),
  indoPak('Indo-Pak'),
  madani('Madani');

  const _Filter(this.label);
  final String label;

  bool includes(MushafEdition edition) => switch (this) {
    all => true,
    indoPak => !edition.isMadani,
    madani => edition.isMadani,
  };
}

enum _PreviewResult { selected, removed }

class MushafPicker extends StatefulWidget {
  const MushafPicker({
    super.key,
    required this.selected,
    this.readerMushaf,
    this.readerPage,
    this.onOpened,
    this.entrance,
    this.repairEdition,
  });

  final String? selected;
  final VoidCallback? onOpened;
  final Animation<double>? entrance;
  final MushafEdition? repairEdition;
  bool get opening => onOpened != null;
  final String? readerMushaf;
  final int? readerPage;

  static const _previewWidth = 540;

  static Iterable<MushafEdition> _recommendedFirst(
    Iterable<MushafEdition> editions,
  ) => editions
      .where((e) => e.recommended)
      .followedBy(editions.where((e) => !e.recommended));

  static void preloadFirstRows(BuildContext context) {
    // Use the card's exact decode size so the picker reuses the bundled
    // previews. No edition downloads are started by the welcome screen.
    final editions = MushafEdition.all.where((e) => !e.legacy);
    for (final edition in _recommendedFirst(editions).take(4)) {
      precacheImage(
        ResizeImage(AssetImage(edition.preview), width: _previewWidth),
        context,
      );
    }
  }

  /// Give existing owners one explicit upgrade offer. Cancelling, going back
  /// or losing connectivity leaves their current offline copy available.
  static Future<bool> offerMadaniUpgrade(BuildContext context) async {
    final edition = MushafEdition.of(MushafEdition.replacementId);
    final state = await StorageManager.localState(edition);
    final current = await StorageManager.getCurrentPage();
    final saved = await StorageManager.saved1441Page();
    if (!context.mounted) return false;
    final result = await showDialog<_PreviewResult>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (_) => _PreviewDialog(
        edition: edition,
        current: false,
        installed: state == LocalMushaf.ready,
        damaged: state == LocalMushaf.damaged,
        offer: true,
        classicPage: current,
        savedPage: current == saved ? null : saved,
        select: (resume) =>
            StorageManager.switchFromClassic(resume: resume, page: current),
      ),
    );
    return result == _PreviewResult.selected;
  }

  @override
  State<MushafPicker> createState() => _MushafPickerState();
}

class _MushafPickerState extends State<MushafPicker> {
  final _installed = <String>{};
  final _damaged = <String>{};
  _Filter _filter = _Filter.all;
  bool _openingLocal = false;
  bool _classicBackup = false;

  @override
  void initState() {
    super.initState();
    _checkDownloads();
  }

  final _checks = <String, Future<LocalMushaf>>{};

  Future<LocalMushaf> _check(MushafEdition edition) =>
      _checks.putIfAbsent(edition.id, () async {
        if (edition == widget.repairEdition) return LocalMushaf.damaged;
        try {
          return await StorageManager.localState(edition);
        } catch (_) {
          // An inaccessible folder must not hide another offline edition.
          return LocalMushaf.missing;
        }
      });

  Future<void> _checkDownloads() async {
    for (final edition in MushafEdition.all) {
      if (!mounted) return;
      // An inactive Classic download can still be offloaded from Settings.
      if (edition.legacy &&
          (widget.opening ||
              widget.repairEdition != null ||
              widget.readerMushaf == edition.id ||
              widget.selected == edition.id)) {
        continue;
      }
      final state = await _check(edition);
      if (!mounted) return;
      if (state == LocalMushaf.ready) {
        setState(() => _installed.add(edition.id));
      } else if (state == LocalMushaf.damaged) {
        setState(() => _damaged.add(edition.id));
      }
    }
    // Recovery only. An older copy may be the last working book after an
    // interrupted update or device restore. Keep it out of the catalogue.
    if (_installed.isEmpty &&
        widget.repairEdition != null &&
        !widget.repairEdition!.legacy) {
      final old = MushafEdition.of(MushafEdition.classicId);
      if (await _check(old) == LocalMushaf.ready && mounted) {
        setState(() => _classicBackup = true);
      }
    }
  }

  bool _upgrading(MushafEdition edition) =>
      (widget.readerMushaf ?? widget.selected) == MushafEdition.classicId &&
      edition.id == MushafEdition.replacementId;

  Future<void> _select(MushafEdition edition, {bool resume = true}) async {
    if (_upgrading(edition)) {
      return StorageManager.switchFromClassic(
        resume: resume,
        page: widget.readerPage,
      );
    }
    if (widget.opening && widget.readerMushaf == null) {
      await StorageManager.startReading(edition);
    } else if (widget.readerMushaf != edition.id ||
        widget.selected != null && widget.selected != edition.id) {
      await StorageManager.selectMushaf(
        edition.id,
        source: widget.readerMushaf,
        page: widget.readerPage,
      );
    }
  }

  void _finish(MushafEdition edition) {
    if (widget.opening) {
      widget.onOpened!();
    } else {
      Navigator.pop(context, edition.id);
    }
  }

  Future<void> _continueOffline(MushafEdition edition) async {
    if (_openingLocal) return;
    setState(() => _openingLocal = true);
    try {
      if (edition.legacy) {
        // Resume the saved Classic location, including the cover or appendix,
        // without overwriting either edition's position or downloading files.
        if (!_classicBackup ||
            await StorageManager.localState(edition) != LocalMushaf.ready) {
          throw StateError('Classic backup unavailable');
        }
        await StorageManager.deferMadaniUpgrade();
        await StorageManager.saveMushaf(edition.id);
      } else {
        await _select(edition);
      }
      if (mounted) _finish(edition);
    } catch (_) {
      if (!mounted) return;
      setState(() => _openingLocal = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open this copy. Try another Mushaf.'),
        ),
      );
    }
  }

  Future<void> _preview(MushafEdition edition) async {
    if (_openingLocal) return;
    final check = _check(edition);
    final upgrade = _upgrading(edition);
    final saved = upgrade ? await StorageManager.saved1441Page() : null;
    final current = upgrade
        ? widget.readerPage ?? await StorageManager.getCurrentPage()
        : null;
    if (!mounted) return;
    final result = await showDialog<_PreviewResult>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (_) => FutureBuilder<LocalMushaf>(
        future: check,
        initialData:
            edition == widget.repairEdition || _damaged.contains(edition.id)
            ? LocalMushaf.damaged
            : _installed.contains(edition.id)
            ? LocalMushaf.ready
            : LocalMushaf.missing,
        builder: (_, snapshot) => _PreviewDialog(
          edition: edition,
          current:
              edition.id == widget.selected || edition == widget.repairEdition,
          installed: snapshot.data == LocalMushaf.ready,
          damaged: snapshot.data == LocalMushaf.damaged,
          classicPage: current,
          savedPage: current == saved ? null : saved,
          select: (resume) => _select(edition, resume: resume),
        ),
      ),
    );
    if (!mounted) return;
    if (result == _PreviewResult.selected) {
      _finish(edition);
    } else if (result == _PreviewResult.removed) {
      setState(() {
        _checks.remove(edition.id);
        _installed.remove(edition.id);
        _damaged.remove(edition.id);
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${edition.title} removed from this device.')),
        );
    }
  }

  Widget _filters() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
    child: GlassSegments(
      labels: [for (final filter in _Filter.values) filter.label],
      index: _filter.index,
      onChanged: (index) => setState(() => _filter = _Filter.values[index]),
    ),
  );

  Widget _reveal(Widget child, double start) {
    final entrance = widget.entrance;
    if (entrance == null) return child;
    final progress = entrance.drive(
      CurveTween(
        curve: Interval(start, start + .38, curve: Curves.easeOutCubic),
      ),
    );
    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .14),
          end: Offset.zero,
        ).animate(progress),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return AdaptiveSurface(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.opening ? null : glassAppBar(context, 'Pick Mushaf'),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth - 32;
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = ((width + 12) / (148 * scale.clamp(1, 1.8)))
                .floor()
                .clamp(1, 4);
            if (widget.opening || widget.repairEdition != null) {
              return ListView(
                padding: const EdgeInsets.only(bottom: 28),
                children: [
                  _welcome(palette),
                  _reveal(_filters(), .49),
                  for (final row in _rows(columns, palette))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: row,
                    ),
                ],
              );
            }
            return Column(
              children: [
                _filters(),
                Expanded(
                  child: ListView(
                    key: ValueKey(_filter),
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                    children: _rows(columns, palette).toList(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _welcome(AppPalette p) {
    final repair = widget.repairEdition;
    final showBook = repair == null;
    final upgrading = repair?.legacy == true;
    final replacement = MushafEdition.of(MushafEdition.replacementId);
    final offline = _installed.isNotEmpty
        ? MushafEdition.of(_installed.first)
        : _classicBackup
        ? MushafEdition.of(MushafEdition.classicId)
        : null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, showBook ? 12 : 28, 20, 18),
      child: Column(
        children: [
          if (showBook)
            const ExcludeSemantics(
              child: SizedBox.square(dimension: 88, child: WelcomeMushaf()),
            )
          else
            const GlassIcon(Icons.cloud_off_rounded, size: 50),
          SizedBox(height: showBook ? 6 : 14),
          _reveal(
            Text(
              repair == null ? 'Choose your Mushaf' : 'Keep reading',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 26,
                height: 1.15,
                fontWeight: FontWeight.w700,
                letterSpacing: -.6,
                color: p.text,
              ),
            ),
            .44,
          ),
          const SizedBox(height: 8),
          _reveal(
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Text(
                repair == null
                    ? 'Preview a page, then download your favourite edition to read offline.'
                    : upgrading
                    ? 'Madani 1441H replaces Madani Classic. Your reading page and Quran bookmarks will carry over.'
                    : '${repair.title} could not open. Repair the download or choose another edition.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
              ),
            ),
            .46,
          ),
          if (repair != null) ...[
            const SizedBox(height: 14),
            if (offline != null) ...[
              FilledButton.icon(
                onPressed: _openingLocal
                    ? null
                    : () => _continueOffline(offline),
                icon: const Icon(Icons.offline_pin_outlined),
                label: Text(
                  'Continue offline with ${offline.title}',
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 6),
            ],
            OutlinedButton.icon(
              onPressed: _openingLocal
                  ? null
                  : () => _preview(upgrading ? replacement : repair),
              icon: Icon(
                upgrading ? Icons.auto_stories_rounded : Icons.refresh_rounded,
              ),
              label: Text(upgrading ? 'Open Madani 1441H' : 'Repair download'),
            ),
          ],
        ],
      ),
    );
  }

  Iterable<Widget> _rows(int columns, AppPalette palette) sync* {
    final availableFirst = widget.repairEdition != null;
    final choices = MushafEdition.all.where(
      (e) => !e.legacy && _filter.includes(e),
    );
    final visible = choices.where(
      (e) =>
          !availableFirst ||
          e != widget.repairEdition && !_installed.contains(e.id),
    );
    final editions = [
      if (availableFirst) ...choices.where((e) => _installed.contains(e.id)),
      ...MushafPicker._recommendedFirst(visible),
    ];
    for (var start = 0; start < editions.length; start += columns) {
      yield _reveal(
        Padding(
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
        ),
        .52 + (start ~/ columns).clamp(0, 2) * .05,
      );
    }
    const old = MushafEdition.classicId;
    if (_filter != _Filter.indoPak &&
        (_installed.contains(old) || _damaged.contains(old))) {
      yield TextButton.icon(
        onPressed: () => _preview(MushafEdition.of(old)),
        icon: const Icon(Icons.delete_outline_rounded, size: 19),
        label: const Text('Remove old Madani download'),
      );
    }
  }

  Widget _card(MushafEdition edition, AppPalette palette) {
    final selected = edition.id == widget.selected;
    final saved = _installed.contains(edition.id);
    final damaged = _damaged.contains(edition.id);
    final status = damaged
        ? 'Needs repair'
        : selected
        ? 'In use'
        : saved
        ? 'Downloaded'
        : edition.downloadSize;
    final icon = damaged
        ? Icons.refresh_rounded
        : selected
        ? Icons.check_circle_rounded
        : saved
        ? Icons.offline_pin_outlined
        : Icons.download_rounded;
    final color = selected ? palette.accent : palette.surfaceMuted;
    return Semantics(
      selected: selected,
      button: true,
      child: GlassPanel(
        radius: 24,
        selected: selected,
        child: InkWell(
          key: ValueKey('mushaf-${edition.id}'),
          onTap: () => _preview(edition),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: AspectRatio(
                    aspectRatio: 1.04,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          edition.preview,
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          excludeFromSemantics: true,
                          cacheWidth: MushafPicker._previewWidth,
                        ),
                        if (edition.recommended)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: _Recommendation(palette: palette),
                          ),
                      ],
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

class _Recommendation extends StatelessWidget {
  const _Recommendation({required this.palette});
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: palette.accent,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: .42)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: 15, color: palette.onAccent),
            const SizedBox(width: 4),
            Text(
              'Recommended',
              style: TextStyle(
                color: palette.onAccent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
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
    required this.damaged,
    required this.select,
    this.offer = false,
    required this.classicPage,
    required this.savedPage,
  });

  final MushafEdition edition;
  final bool current, installed, damaged, offer;
  final int? classicPage, savedPage;
  final Future<void> Function(bool) select;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

// Keep the whole dialog width available when zooming a narrow scan in
// landscape. Prevent panning a zoomed page into the empty letterbox margins.
class _PreviewZoom extends TransformationController {
  _PreviewZoom(this.aspectRatio);

  final double aspectRatio;
  final viewport = GlobalKey();

  void toggle() {
    final size = viewport.currentContext?.size;
    if (size == null) return;
    if (value.getMaxScaleOnAxis() > 1.001) {
      value = Matrix4.identity();
      return;
    }
    final scale = (size.aspectRatio / aspectRatio).clamp(2.0, 5.0);
    final shift = size.center(Offset.zero) * (1 - scale);
    value = Matrix4.identity()
      ..translateByDouble(shift.dx, shift.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  // A vertical drag recognizer on the surrounding scroll view can win
  // before InteractiveViewer starts panning. Only intercept that drag when
  // zoomed in. The dialog can still be scrolled by dragging outside the scan.
  void panVertical(DragUpdateDetails drag) {
    final offset = value.getTranslation();
    value = value.clone()
      ..setTranslationRaw(offset.x, offset.y + drag.delta.dy, 0);
  }

  @override
  set value(Matrix4 next) {
    final scale = next.getMaxScaleOnAxis();
    final size = scale > 1 ? viewport.currentContext?.size : null;
    if (size == null) {
      super.value = next;
      return;
    }
    final page = applyBoxFit(
      BoxFit.contain,
      Size(aspectRatio, 1),
      size,
    ).destination;
    double bound(double offset, double extent, double painted) {
      final center = extent * (1 - scale) / 2;
      final limit = ((painted * scale - extent) / 2).clamp(
        0.0,
        double.infinity,
      );
      return offset.clamp(center - limit, center + limit);
    }

    final offset = next.getTranslation();
    super.value = next.clone()
      ..setTranslationRaw(
        bound(offset.x, size.width, page.width),
        bound(offset.y, size.height, page.height),
        0,
      );
  }
}

class _PreviewDialogState extends State<_PreviewDialog> {
  MushafDownloadProgress? _progress;
  String? _error;
  bool _cancelling = false;
  bool _resume = true;

  late final _zoom = _PreviewZoom(widget.edition.aspectRatio);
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

  Future<void> _use() async {
    if (_progress != null) return;
    final edition = widget.edition;
    setState(() {
      _error = null;
      _progress = const MushafDownloadProgress('Checking local Mushaf');
    });
    try {
      if (!widget.installed) {
        await StorageManager.ensureMushafDownloaded(
          edition.id,
          edition.version,
          repair: widget.damaged,
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
        );
      }
      if (!mounted || _cancelling) return;
      await widget.select(widget.savedPage != null && _resume);
      if (mounted) Navigator.pop(context, _PreviewResult.selected);
    } catch (_) {
      if (mounted && !_cancelling) {
        setState(
          () => _error =
              "Couldn't open this Mushaf. Check your connection and free space, then try again.",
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
    if (_progress != null ||
        widget.current ||
        (!widget.installed && !widget.damaged)) {
      return;
    }
    final edition = widget.edition;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Remove download?'),
        content: Text(
          edition.legacy
              ? 'Madani Classic is no longer available to download. Your bookmarks, reading progress and audio will stay on this device.'
              : 'Remove ${edition.title} from this device? Your bookmarks, reading progress and audio will stay. You can download the pages again at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _error = null;
      _progress = const MushafDownloadProgress('Removing download');
    });
    try {
      await StorageManager.removeMushafDownload(edition.id);
      if (mounted) Navigator.pop(context, _PreviewResult.removed);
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

  @override
  Widget build(BuildContext context) {
    final edition = widget.edition;
    final palette = AppPalette.of(context);
    final progress = _progress;
    return PopScope(
      canPop: progress == null,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: GlassPanel(
          floating: true,
          radius: 32,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          edition.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.surfaceText,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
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
                            onPressed: _zoom.toggle,
                            tooltip: enlarged
                                ? 'Reset sample zoom'
                                : 'Zoom sample',
                            icon: Icon(
                              enlarged
                                  ? Icons.zoom_out_map_rounded
                                  : Icons.zoom_in_rounded,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height:
                        (MediaQuery.sizeOf(context).height *
                                (widget.offer ? .36 : .52))
                            .clamp(150, 540),
                    child: ValueListenableBuilder<Matrix4>(
                      valueListenable: _zoom,
                      builder: (_, matrix, viewer) => GestureDetector(
                        onVerticalDragUpdate: matrix.getMaxScaleOnAxis() > 1.001
                            ? _zoom.panVertical
                            : null,
                        child: viewer,
                      ),
                      child: InteractiveViewer(
                        key: _zoom.viewport,
                        transformationController: _zoom,
                        maxScale: 5,
                        child: Image.asset(
                          edition.preview,
                          fit: BoxFit.contain,
                          semanticLabel: 'Page preview. Pinch to zoom.',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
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
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(_error!, textAlign: TextAlign.center),
                      ),
                    if (widget.classicPage case final int page) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          page < edition.firstPage || page > edition.lastPage
                              ? '1441H opens at the nearest Quran page. Classic covers and end pages have no equivalent. Your original bookmarks stay saved.'
                              : 'Madani 1441H replaces Classic with a clearer scan of the same 604 Quran pages. Your position and Quran bookmarks carry over. You can also switch later in Settings → Pick Mushaf.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (widget.savedPage case final int saved)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Resume 1441H on page ${edition.printedNumber(saved)}',
                          ),
                          subtitle: const Text(
                            'Turn off to replace this position with your Classic position.',
                          ),
                          value: _resume,
                          onChanged: (value) => setState(() => _resume = value),
                        ),
                    ],
                    if (widget.current && !widget.damaged)
                      Text(
                        'In use. Switch to another Mushaf before removing this download.',
                        style: TextStyle(
                          color: palette.surfaceMuted,
                          fontSize: 13,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    if (!edition.legacy &&
                        !widget.installed &&
                        (!widget.current || widget.damaged))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          'Allow about ${edition.installationMB} MB of free space during installation.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: palette.surfaceMuted,
                          ),
                        ),
                      ),
                    if (!edition.legacy && (!widget.current || widget.damaged))
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.accent,
                          foregroundColor: palette.onAccent,
                        ),
                        onPressed: _use,
                        child: Text(
                          widget.damaged
                              ? 'Repair · ${edition.downloadSize}'
                              : widget.installed
                              ? 'Use this Mushaf'
                              : 'Download and use · ${edition.downloadSize}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (!widget.offer &&
                        (widget.installed || widget.damaged) &&
                        !widget.current)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        onPressed: _remove,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                        ),
                        label: const Text('Remove download'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        widget.offer
                            ? 'Keep reading offline'
                            : widget.current && !widget.damaged
                            ? 'Close'
                            : 'Cancel',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
