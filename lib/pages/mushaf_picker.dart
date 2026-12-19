import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/edition_comparison.dart';
import '../components/edition_matcher.dart';
import '../components/glass.dart';
import '../components/translation_modal.dart';
import '../components/welcome_mushaf.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';

Color _ink(AppPalette p) =>
    p.isDark ? const Color(0xFF93D5C0) : const Color(0xFF155748);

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
    final preferReplacement = widget.repairEdition?.legacy == true;
    final replacement = MushafEdition.of(MushafEdition.replacementId);
    for (final edition in [
      if (preferReplacement) replacement,
      ...MushafEdition.all.where((e) => !preferReplacement || e != replacement),
    ]) {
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
    // An installed 1441H copy may have a separate saved position.
    if (_upgrading(edition)) return _preview(edition);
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

  Future<void> _match() async {
    final palette = AppPalette.of(context);
    final result = await Navigator.push<MushafEdition>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            Theme(data: palette.toThemeData(), child: const EditionMatcher()),
      ),
    );
    if (mounted && result != null) await _preview(result);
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
    // Comparison can return another edition to inspect, never a selection.
    final result = await showDialog<Object>(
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
          compareWith: widget.selected,
          readingPage: widget.readerMushaf == edition.id
              ? widget.readerPage
              : null,
          checking:
              snapshot.connectionState != ConnectionState.done &&
              snapshot.data == LocalMushaf.missing,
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
    if (result is MushafEdition) {
      await _preview(result);
    } else if (result == _PreviewResult.selected) {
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
        appBar: widget.opening
            ? null
            : glassAppBar(
                context,
                'Pick Mushaf',
                actions: [
                  IconButton(
                    tooltip: 'Match my printed Mushaf',
                    icon: const Icon(Icons.manage_search_rounded),
                    onPressed: _match,
                  ),
                ],
              ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final intro = widget.opening || widget.repairEdition != null;
            final split =
                intro &&
                constraints.maxWidth >= 540 &&
                constraints.maxWidth > constraints.maxHeight;
            final headerWidth = split ? constraints.maxWidth * .40 : 0.0;
            final width = constraints.maxWidth - headerWidth - 32;
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = ((width + 12) / (148 * scale.clamp(1, 1.8)))
                .floor()
                .clamp(1, 4);
            if (intro && !split) {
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
            final catalogue = Column(
              children: [
                _reveal(_filters(), .49),
                Expanded(
                  child: ListView(
                    key: ValueKey(_filter),
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                    children: _rows(columns, palette).toList(),
                  ),
                ),
              ],
            );
            if (!split) return catalogue;
            return Row(
              children: [
                SizedBox(
                  width: headerWidth,
                  child: SingleChildScrollView(
                    child: _welcome(palette, compact: true),
                  ),
                ),
                Expanded(child: catalogue),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _welcome(AppPalette p, {bool compact = false}) {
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
      padding: EdgeInsets.fromLTRB(
        20,
        compact
            ? 8
            : showBook
            ? 12
            : 24,
        compact ? 4 : 20,
        compact ? 8 : 14,
      ),
      child: Column(
        children: [
          if (showBook)
            const ExcludeSemantics(
              child: SizedBox.square(dimension: 88, child: WelcomeMushaf()),
            )
          else
            GlassIcon(
              upgrading ? Icons.auto_stories_outlined : Icons.cloud_off_rounded,
              size: compact ? 40 : 50,
            ),
          SizedBox(height: showBook || compact ? 6 : 14),
          _reveal(
            Text(
              repair == null ? 'Choose your Mushaf' : 'Keep reading',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: compact ? 23 : 26,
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
                    ? 'Tap a page to preview it before downloading.'
                    : upgrading
                    ? 'Madani Classic could not open. Madani 1441H has the same 604 Quran pages. Your bookmarks stay saved.'
                    : '${repair.title} could not open. Repair the download or choose another edition.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: p.text.withValues(alpha: .82),
                ),
              ),
            ),
            .46,
          ),
          if (repair == null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _ink(p),
                minimumSize: const Size(48, 46),
                side: BorderSide(color: _ink(p).withValues(alpha: .5)),
              ),
              icon: const Icon(Icons.manage_search_rounded, size: 22),
              onPressed: _match,
              label: const Text(
                'Match my printed Mushaf',
                textAlign: TextAlign.center,
              ),
            ),
          ],
          if (widget.opening) ...[
            if (repair != null && offline == null) const SizedBox(height: 12),
            TextButton.icon(
              key: const ValueKey('read-without-download'),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: repair != null && offline == null
                    ? (p.isDark ? p.surface : Colors.white)
                    : _ink(p),
                backgroundColor: repair != null && offline == null
                    ? _ink(p)
                    : null,
              ),
              onPressed: _openingLocal
                  ? null
                  : () => TranslationModal.readWithoutDownload(context),
              icon: const Icon(Icons.auto_stories_outlined, size: 20),
              label: const Text(
                'Read without downloading',
                textAlign: TextAlign.center,
              ),
            ),
          ],
          if (repair != null) ...[
            SizedBox(height: compact ? 2 : 8),
            if (offline != null) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _ink(p),
                  foregroundColor: p.isDark ? p.surface : Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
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
            if (!upgrading || offline != replacement)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: _openingLocal
                    ? null
                    : () => _preview(upgrading ? replacement : repair),
                icon: Icon(
                  upgrading
                      ? Icons.auto_stories_rounded
                      : Icons.refresh_rounded,
                ),
                label: Text(
                  upgrading ? 'Open Madani 1441H' : 'Repair download',
                  textAlign: TextAlign.center,
                ),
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
    final color = selected || saved
        ? _ink(palette)
        : palette.surfaceText.withValues(alpha: .82);
    final compact = MediaQuery.sizeOf(context).height < 500;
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
                    aspectRatio: compact ? 1.58 : 1.16,
                    child: Image.asset(
                      edition.preview,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      excludeFromSemantics: true,
                      cacheWidth: MushafPicker._previewWidth,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (edition.recommended)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: palette.accent,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Recommended',
                            style: TextStyle(
                              color: palette.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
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
                  style: TextStyle(
                    color: _ink(palette),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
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
    required this.damaged,
    required this.select,
    this.offer = false,
    this.compareWith,
    this.readingPage,
    this.checking = false,
    required this.classicPage,
    required this.savedPage,
  });

  final MushafEdition edition;
  final bool current, installed, damaged, offer;
  final String? compareWith;
  final int? readingPage;
  final bool checking;
  final int? classicPage, savedPage;
  final Future<void> Function(bool) select;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  MushafDownloadProgress? _progress;
  String? _error;
  bool _cancelling = false;
  bool _resume = true;
  bool _confirmRemove = false;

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
    setState(() {
      _confirmRemove = false;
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
    if (_confirmRemove) {
      return AlertDialog(
        scrollable: true,
        title: const Text('Remove download?'),
        content: Text(
          edition.legacy
              ? 'Madani Classic is no longer available to download. Your bookmarks, reading progress and audio will stay on this device.'
              : 'Remove ${edition.title} from this device? Your bookmarks, reading progress and audio will stay. You can download the pages again at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() => _confirmRemove = false),
            child: const Text('Keep'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: _remove,
            child: const Text('Remove'),
          ),
        ],
      );
    }
    final progress = _progress;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 540 && size.width > size.height;
    final page = widget.readingPage;
    final printedPage =
        page != null &&
            page >= edition.firstAyahPage &&
            page <= edition.lastAyahPage
        ? edition.printedNumber(page)
        : null;
    final title = Semantics(
      header: true,
      child: Text(
        edition.title,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: palette.surfaceText,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final preview = InteractiveViewer(
      maxScale: 5,
      child: Image.asset(
        edition.preview,
        fit: BoxFit.contain,
        semanticLabel: 'Page preview',
      ),
    );
    final actions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (progress == null &&
            !edition.legacy &&
            !widget.offer &&
            !widget.damaged)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: _ink(palette)),
            onPressed: () async {
              final next = await Navigator.of(context).push<MushafEdition>(
                MaterialPageRoute(
                  builder: (_) => Theme(
                    data: palette.toThemeData(),
                    child: EditionComparison(
                      edition: edition,
                      current: widget.compareWith,
                    ),
                  ),
                ),
              );
              if (context.mounted && next != null && next != edition) {
                Navigator.pop(context, next);
              }
            },
            icon: const Icon(Icons.compare_rounded, size: 20),
            label: const Text('Compare editions', textAlign: TextAlign.center),
          )
        else
          const SizedBox(height: 14),
        if (progress != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _cancelling ? 'Cancelling…' : progress.message,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(value: progress.value, color: palette.accent),
          if (progress.cancel != null)
            TextButton(
              onPressed: _cancelling ? null : _cancel,
              child: const Text('Cancel download'),
            ),
        ] else ...[
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          if (widget.classicPage case final int original) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                original < edition.firstPage || original > edition.lastPage
                    ? 'Classic covers and end pages have no equivalent. The nearest Quran page is ${edition.printedNumber(original.clamp(edition.firstPage, edition.lastPage))}. Your bookmarks stay saved.'
                    : 'Classic page ${edition.printedNumber(original)} corresponds to the same page in Madani 1441H. Your Quran bookmarks carry over.',
                textAlign: TextAlign.center,
              ),
            ),
            if (widget.savedPage case final int saved)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Resume 1441H on page ${edition.printedNumber(saved)}',
                ),
                subtitle: Text(
                  'Turn off to replace this position with page ${edition.printedNumber(original.clamp(edition.firstPage, edition.lastPage))} from Classic.',
                ),
                value: _resume,
                onChanged: (value) => setState(() => _resume = value),
              ),
          ],
          if (widget.installed && !widget.offer)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                widget.current
                    ? printedPage == null
                          ? 'Your current Mushaf · Available offline'
                          : 'Your current Mushaf · Page $printedPage'
                    : 'Downloaded · Ready to read offline',
                style: TextStyle(
                  color: palette.surfaceText.withValues(alpha: .82),
                  fontSize: 13,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          if (widget.damaged && !edition.legacy)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Only the page files will be replaced. Your bookmarks and reading progress stay saved.',
                textAlign: TextAlign.center,
              ),
            ),
          if (!edition.legacy &&
              !widget.installed &&
              (!widget.current || widget.damaged))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Allow about ${edition.installationMB} MB of free space while installing.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: palette.surfaceText.withValues(alpha: .82),
                ),
              ),
            ),
          if (!edition.legacy && (!widget.current || widget.damaged))
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _ink(palette),
                foregroundColor: palette.isDark
                    ? palette.surface
                    : Colors.white,
              ),
              onPressed: widget.checking ? null : _use,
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
              onPressed: () => setState(() => _confirmRemove = true),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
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
    );
    return PopScope(
      canPop: progress == null,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        backgroundColor: Colors.transparent,
        constraints: BoxConstraints(maxWidth: wide ? 700 : 440, maxHeight: 870),
        elevation: 0,
        child: GlassPanel(
          floating: true,
          radius: 32,
          child: ColoredBox(
            color: palette.surface.withValues(alpha: .63),
            child: wide
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: SizedBox.expand(child: preview),
                        ),
                        const SizedBox(width: 14),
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
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        title,
                        const SizedBox(height: 14),
                        SizedBox(
                          height: (size.height * (widget.offer ? .36 : .46))
                              .clamp(150, 540),
                          child: preview,
                        ),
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
