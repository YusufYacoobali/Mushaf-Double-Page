import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/edition_preview.dart';
import '../components/edition_matcher.dart';
import '../components/glass.dart';
import '../components/translation_modal.dart';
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

  static Future<void> _install(
    MushafEdition edition,
    bool repair,
    MushafProgressCallback report,
  ) => StorageManager.ensureMushafDownloaded(
    edition.id,
    edition.version,
    repair: repair,
    onProgress: report,
  );

  /// Give existing owners one explicit upgrade offer. Cancelling, going back
  /// or losing connectivity leaves their current offline copy available.
  static Future<bool> offerMadaniUpgrade(BuildContext context) async {
    final edition = MushafEdition.of(MushafEdition.replacementId);
    final state = await StorageManager.localState(edition);
    final current = await StorageManager.getCurrentPage();
    final saved = await StorageManager.saved1441Page();
    if (!context.mounted) return false;
    final result = await showDialog<EditionPreviewAction>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (_) => EditionPreview(
        edition: edition,
        current: false,
        installed: state == LocalMushaf.ready,
        damaged: state == LocalMushaf.damaged,
        offer: true,
        install: (report) =>
            _install(edition, state == LocalMushaf.damaged, report),
        classicPage: current,
        savedPage: current == saved ? null : saved,
        select: (resume) =>
            StorageManager.switchFromClassic(resume: resume, page: current),
      ),
    );
    return result == EditionPreviewAction.selected;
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
    if (widget.selected == MushafEdition.classicId) _filter = _Filter.madani;
    _checkDownloads();
  }

  final _checks = <String, Future<LocalMushaf>>{};

  Future<LocalMushaf> _check(MushafEdition edition) =>
      _checks.putIfAbsent(edition.id, () async {
        if (edition == widget.repairEdition) return LocalMushaf.damaged;
        try {
          final state = await StorageManager.localState(edition);
          // The OS may have removed an active copy's files while the reader
          // was in the background. Keep repair reachable from the library.
          if (state == LocalMushaf.missing &&
              widget.readerMushaf == edition.id &&
              widget.selected == edition.id) {
            return LocalMushaf.damaged;
          }
          return state;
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
      widget.selected != MushafEdition.replacementId &&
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
        builder: (_) => Theme(
          data: palette.toThemeData(),
          child: EditionMatcher(
            preview: _inspect,
            initialMadani: _filter == _Filter.all
                ? null
                : _filter == _Filter.madani,
          ),
        ),
      ),
    );
    if (mounted && result != null) _finish(result);
  }

  Future<void> _preview(MushafEdition edition) async {
    final opened = await _inspect(context, edition);
    if (mounted && opened != null) _finish(opened);
  }

  bool _previewing = false;

  // Keep the matcher on the route stack so dismissing a sample retains all
  // filters and the result scroll position. Only an actual switch closes it.
  Future<MushafEdition?> _inspect(
    BuildContext source,
    MushafEdition edition,
  ) async {
    if (_openingLocal || _previewing) return null;
    _previewing = true;
    try {
      while (mounted && source.mounted) {
        final result = await _showPreview(source, edition);
        if (result is MushafEdition) {
          edition = result;
          continue;
        }
        if (result == EditionPreviewAction.selected) return edition;
        if (mounted && result == EditionPreviewAction.removed) {
          setState(() {
            _checks.remove(edition.id);
            _installed.remove(edition.id);
            _damaged.remove(edition.id);
          });
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('${edition.title} removed from this device.'),
              ),
            );
        }
        return null;
      }
      return null;
    } finally {
      _previewing = false;
    }
  }

  Future<Object?> _showPreview(
    BuildContext source,
    MushafEdition edition,
  ) async {
    final check = _check(edition);
    final upgrade = _upgrading(edition);
    final saved = upgrade ? await StorageManager.saved1441Page() : null;
    final current = upgrade
        ? widget.readerPage ?? await StorageManager.getCurrentPage()
        : null;
    if (!mounted || !source.mounted || ModalRoute.isCurrentOf(source) != true) {
      return null;
    }
    return showDialog<Object>(
      context: source,
      animationStyle: AppMotion.style(source),
      builder: (_) => FutureBuilder<LocalMushaf>(
        future: check,
        initialData:
            edition == widget.repairEdition || _damaged.contains(edition.id)
            ? LocalMushaf.damaged
            : _installed.contains(edition.id)
            ? LocalMushaf.ready
            : LocalMushaf.missing,
        builder: (_, snapshot) => EditionPreview(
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
          recovering: widget.repairEdition == edition,
          installed: snapshot.data == LocalMushaf.ready,
          damaged: snapshot.data == LocalMushaf.damaged,
          classicPage: current,
          savedPage: current == saved ? null : saved,
          install: (report) async {
            await MushafPicker._install(
              edition,
              snapshot.data == LocalMushaf.damaged,
              report,
            );
            if (!mounted) return;
            setState(() {
              _installed.add(edition.id);
              _damaged.remove(edition.id);
              _checks[edition.id] = Future.value(LocalMushaf.ready);
            });
          },
          select: (resume) => _select(edition, resume: resume),
        ),
      ),
    );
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
            final headerWidth = split
                ? constraints.maxWidth *
                      (widget.repairEdition == null ? .36 : .41)
                : 0.0;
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
    final ready = _installed.where((id) => id != repair?.id);
    final offline = ready.isNotEmpty
        ? MushafEdition.of(ready.first)
        : _classicBackup
        ? MushafEdition.of(MushafEdition.classicId)
        : null;
    final showLines =
        offline != null &&
        MushafEdition.all.any((e) => e != offline && e.name == offline.name);
    final primaryTextReader = repair != null && offline == null;
    final readNow = TextButton.icon(
      key: const ValueKey('read-without-download'),
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        foregroundColor: primaryTextReader ? p.onAccent : p.accent,
        backgroundColor: primaryTextReader ? p.accent : null,
      ),
      onPressed: _openingLocal
          ? null
          : () => TranslationModal.readWithoutDownload(context),
      icon: const Icon(Icons.auto_stories_outlined, size: 20),
      label: const Text(
        'Read without downloading',
        textAlign: TextAlign.center,
      ),
    );
    final outline = OutlinedButton.styleFrom(
      foregroundColor: p.accent,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      side: BorderSide(color: p.accent.withValues(alpha: .4)),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        compact
            ? 8
            : showBook
            ? 8
            : 22,
        compact ? 4 : 20,
        compact ? 8 : 14,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 386),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showBook)
                Center(
                  child: ExcludeSemantics(
                    child: SizedBox.square(
                      dimension: compact ? 130 : 96,
                      child: const WelcomeMushaf(),
                    ),
                  ),
                )
              else
                Center(
                  child: GlassIcon(
                    upgrading
                        ? Icons.auto_stories_outlined
                        : Icons.cloud_off_rounded,
                    size: compact ? 40 : 50,
                  ),
                ),
              SizedBox(height: showBook || compact ? 6 : 12),
              _reveal(
                Semantics(
                  header: true,
                  child: Text(
                    showBook ? 'Choose your Mushaf' : 'Keep reading',
                    textAlign: TextAlign.center,
                    style: AppPalette.heading(compact ? 24 : 29, color: p.text),
                  ),
                ),
                .44,
              ),
              const SizedBox(height: 8),
              _reveal(
                Text(
                  repair == null
                      ? 'Preview a page before you download.'
                      : upgrading
                      ? 'Madani Classic could not open. Madani 1441H has the same 604 Quran pages. Your bookmarks stay saved.'
                      : '${repair.title} could not open. Your bookmarks are safe.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.45,
                    color: p.muted,
                    letterSpacing: 0,
                  ),
                ),
                .46,
              ),
              SizedBox(height: compact ? 14 : 16),
              if (repair == null)
                OutlinedButton.icon(
                  style: outline,
                  icon: const Icon(Icons.manage_search_rounded, size: 22),
                  onPressed: _match,
                  label: const Text(
                    'Match my printed Mushaf',
                    textAlign: TextAlign.center,
                  ),
                )
              else ...[
                if (offline != null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.onAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    onPressed: _openingLocal
                        ? null
                        : () => _continueOffline(offline),
                    icon: const Icon(Icons.offline_pin_outlined),
                    label: Text(
                      'Continue offline with ${showLines ? offline.title : offline.name}',
                      textAlign: TextAlign.center,
                    ),
                  )
                else if (widget.opening)
                  readNow,
                if (!upgrading || offline != replacement) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: outline,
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
              if (widget.opening && !primaryTextReader) readNow,
            ],
          ),
        ),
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
      if (availableFirst)
        ...choices.where(
          (e) => e != widget.repairEdition && _installed.contains(e.id),
        ),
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
        ? palette.accent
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
                    aspectRatio: compact ? 1.44 : 1.16,
                    child: Image.asset(
                      edition.preview,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      excludeFromSemantics: true,
                      cacheWidth: MushafPicker._previewWidth,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  edition.name,
                  style: TextStyle(
                    fontSize: 15.5,
                    height: 1.28,
                    letterSpacing: -.15,
                    fontWeight: FontWeight.w600,
                    color: palette.surfaceText,
                  ),
                ),
                if (edition.recommended)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(Icons.star_rounded, size: 16, color: palette.gold),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Recommended',
                            style: TextStyle(
                              color: palette.gold,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const Spacer(),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Text(
                        '${edition.lines} lines',
                        style: TextStyle(
                          color: palette.surfaceMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: color, size: 16),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              status,
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
