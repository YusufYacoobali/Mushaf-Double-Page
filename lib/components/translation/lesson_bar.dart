import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/quran_audio.dart' show quranAyahCounts;
import '../../utils/app_motion.dart';
import '../../utils/app_palette.dart';
import '../../utils/go_to.dart';
import '../../utils/juz_quarters.dart';
import '../../utils/page_ayah_index.dart';
import '../../utils/preference_write.dart';
import '../../utils/surah_mapper.dart';
import '../glass.dart';

typedef LessonStop = ({VerseReference verse, int page, String mushaf});

/// Only verses the student deliberately keeps are listed. Preserve teaching
/// order, even across surahs. Page numbers are local to the original edition.
class LessonList {
  static const key = 'quran_lesson_v1';
  static Future<bool>? _writing;
  final List<LessonStop> stops;
  const LessonList(this.stops);

  static Future<LessonList> load() async {
    await _writing;
    final raw = (await SharedPreferences.getInstance()).get(key);
    if (raw == null) return const LessonList([]);
    if (raw is! List) throw const FormatException();
    final stops = <LessonStop>[];
    final seen = <VerseReference>{};
    for (final row in raw) {
      if (row is! String) throw const FormatException();
      if (row.split(':') case [
        final chapter,
        final number,
        final file,
        final id,
      ]) {
        final s = int.parse(chapter),
            a = int.parse(number),
            page = int.parse(file);
        if (s <= 0 ||
            s > quranAyahCounts.length ||
            a <= 0 ||
            a > quranAyahCounts[s - 1] ||
            page < 0 ||
            id.isEmpty ||
            !seen.add((s, a))) {
          throw const FormatException();
        }
        stops.add((verse: (s, a), page: page, mushaf: id));
      } else {
        throw const FormatException();
      }
    }
    return LessonList(List.unmodifiable(stops));
  }

  bool contains(VerseReference verse) => stops.any((s) => s.verse == verse);

  LessonList toggle(LessonStop stop) => LessonList(
    List.unmodifiable([
      for (final item in stops)
        if (item.verse != stop.verse) item,
      if (!contains(stop.verse)) stop,
    ]),
  );

  Future<bool> save() async {
    if (_writing != null) return false;
    final operation = _write();
    _writing = operation;
    try {
      return await operation;
    } finally {
      _writing = null;
    }
  }

  Future<bool> _write() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rows = [
        for (final (:verse, :page, :mushaf) in stops)
          '${verse.$1}:${verse.$2}:$page:$mushaf',
      ];
      return await writePreference(prefs, () => prefs.setStringList(key, rows));
    } catch (_) {
      return false;
    }
  }

  String references(String mushaf) => [
    'Quran lesson',
    for (final (index, stop) in stops.indexed)
      '${index + 1}. ${surahNameFromNumber(stop.verse.$1, mushaf)} ${stop.verse.$1}:${stop.verse.$2}',
  ].join('\n');
}

class LessonBar extends StatefulWidget {
  const LessonBar({super.key, required this.here, required this.onOpen});
  final LessonStop here;
  final ValueChanged<LessonStop> onOpen;

  @override
  State<LessonBar> createState() => _LessonBarState();
}

class _LessonBarState extends State<LessonBar> {
  LessonList? _list;
  LessonPage? _lessonPage;
  bool _error = false;
  bool _unreadable = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final next = await LessonList.load();
      if (mounted) {
        setState(() {
          _list = next;
          _error = _unreadable = false;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _unreadable = error is FormatException;
      });
    }
  }

  Future<void> _recover() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Start a new lesson?'),
        content: const Text(
          'The saved list cannot be read. Starting again removes the whole list. Your bookmarks and reading positions will stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Start again'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    // A pending write may have repaired the list while the dialog was open.
    await _load();
    if (mounted && _unreadable) await _save(const LessonList([]));
  }

  Future<void> _jump() async {
    final (:mushaf, :page, :verse) = widget.here;
    final choice = await GoToDialog(
      mushaf: mushaf,
      page: page,
      surah: verse.$1,
      currentAyah: verse.$2,
      lessonPage: _lessonPage,
      onLessonPage: (value) => _lessonPage = value,
    ).open(context);
    if (!mounted || choice == null) return;
    final first = PageAyahIndex.ayahsForPage(
      choice.page,
      mushaf: mushaf,
    ).firstOrNull;
    if (first == null) return;
    widget.onOpen((
      mushaf: mushaf,
      page: choice.page,
      verse: (choice.surah ?? first.surah, choice.ayah ?? first.ayah),
    ));
  }

  Future<void> _save(LessonList list) async {
    if (_busy) return;
    setState(() => _busy = true);
    final saved = await list.save();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved) {
        _list = list;
        _error = _unreadable = false;
      }
    });
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t update your lesson. Please try again.'),
        ),
      );
    }
  }

  Future<void> _review() async {
    final list = _list;
    if (list == null || _busy) return;
    final stop = await showModalBottomSheet<LessonStop>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: AppMotion.style(context),
      builder: (ctx) => _LessonSheet(
        list: list,
        here: widget.here,
        onSaved: (updated) {
          if (mounted) setState(() => _list = updated);
        },
      ),
    );
    if (!mounted) return;
    if (stop != null) widget.onOpen(stop);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final here = widget.here;
    final saved = list?.contains(here.verse) ?? false;
    final chip = '${here.verse.$1}:${here.verse.$2}';
    return Material(
      color: AppPalette.evergreen,
      borderRadius: BorderRadius.circular(22),
      child: LayoutBuilder(
        builder: (context, box) {
          final compact =
              box.maxWidth < 324 ||
              MediaQuery.textScalerOf(context).scale(14) > 18;
          Widget action(
            String title,
            IconData icon,
            String tooltip,
            VoidCallback? tap, {
            bool gold = false,
          }) {
            final color = gold ? const Color(0xffffdb92) : Colors.white;
            return Expanded(
              child: Tooltip(
                message: tooltip,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                    disabledForegroundColor: Colors.white54,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: tap,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 20,
                        color: tap == null
                            ? Colors.white54
                            : AppPalette.champagne,
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tap == null ? Colors.white54 : color,
                              fontSize: 14,
                              fontFamily: 'Inter',
                              fontVariations: const [
                                FontVariation('wght', 580),
                              ],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }

          const divider = SizedBox(
            height: 22,
            child: VerticalDivider(color: Colors.white24),
          );
          return Row(
            children: [
              action(
                'Go to',
                Icons.near_me_outlined,
                'Go to ayah or page',
                _jump,
              ),
              divider,
              if (_error) ...[
                action(
                  'Retry',
                  Icons.refresh_rounded,
                  'Retry lesson list',
                  _busy ? null : _load,
                ),
                if (_unreadable)
                  action(
                    'Reset',
                    Icons.restart_alt_rounded,
                    'Reset unreadable list',
                    _busy ? null : _recover,
                  ),
              ] else ...[
                action(
                  saved ? 'Kept' : 'Keep',
                  saved
                      ? Icons.bookmark_added_rounded
                      : Icons.bookmark_add_outlined,
                  saved ? 'Remove $chip from lesson' : 'Keep $chip in lesson',
                  list == null || _busy ? null : () => _save(list.toggle(here)),
                  gold: saved,
                ),
                divider,
                action(
                  'List · ${list?.stops.length ?? 0}',
                  Icons.format_list_numbered_rounded,
                  'Lesson passages',
                  list == null || _busy ? null : _review,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _LessonSheet extends StatefulWidget {
  const _LessonSheet({
    required this.list,
    required this.here,
    required this.onSaved,
  });
  final LessonList list;
  final LessonStop here;
  final ValueChanged<LessonList> onSaved;
  @override
  State<_LessonSheet> createState() => _LessonSheetState();
}

class _LessonSheetState extends State<_LessonSheet> {
  late LessonList _list = widget.list;
  ({LessonList list, int index})? _undo;
  String? _message;
  bool _busy = false;

  Future<void> _update(LessonList next, {int? removed}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final saved = await next.save();
    if (!mounted) return;
    if (saved) widget.onSaved(next);
    setState(() {
      _busy = false;
      if (saved) {
        _undo = removed == null ? null : (list: _list, index: removed);
        _list = next;
      }
      _message = saved
          ? null
          : 'Couldn’t update your lesson. Please try again.';
    });
  }

  Future<void> _clear() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Clear this lesson?'),
        content: Text(
          'Remove every reference from this list. Your reading positions and bookmarks will stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Clear list'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await _update(const LessonList([]));
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(
        ClipboardData(text: _list.references(widget.here.mushaf)),
      );
      if (mounted) setState(() => _message = 'References copied');
    } catch (_) {
      if (mounted) setState(() => _message = 'Couldn’t copy the references.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final stops = _list.stops;
    final undo = _undo;
    // Keep Undo exactly where the removed row was, even far down the list.
    final rows = undo?.list.stops ?? stops;
    return GlassSheet(
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .86,
          ),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            itemCount: rows.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Lesson passages',
                            style: AppPalette.heading(22, color: p.surfaceText),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close lesson list',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    Text(
                      rows.isEmpty
                          ? 'Use Go to for the teacher’s ayah or printed page. Tap Keep to collect references here, in lesson order.'
                          : 'Tap an ayah to revisit it. This list stays on your device.',
                      style: TextStyle(color: p.surfaceMuted, height: 1.5),
                    ),
                    if (stops.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          FilledButton.icon(
                            onPressed: _busy ? null : _copy,
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            label: const Text('Copy references'),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _clear,
                            style: TextButton.styleFrom(
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.error,
                            ),
                            child: const Text('Clear list'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_message != null)
                      Semantics(liveRegion: true, child: Text(_message!)),
                  ],
                );
              }
              final stop = rows[i - 1], v = stop.verse;
              final ref = '${v.$1}:${v.$2}';
              if (undo != null && undo.index == i - 1) {
                return Semantics(
                  liveRegion: true,
                  child: ListTile(
                    title: Text('Removed $ref'),
                    trailing: TextButton(
                      onPressed: _busy ? null : () => _update(undo.list),
                      child: const Text('Undo'),
                    ),
                  ),
                );
              }
              final index = undo != null && i - 1 > undo.index ? i - 2 : i - 1;
              final selected = v == widget.here.verse;
              return Material(
                color: selected ? p.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 14,
                    end: 4,
                  ),
                  minLeadingWidth: 20,
                  selected: selected,
                  selectedColor: p.surfaceText,
                  enabled: !_busy,
                  leading: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: p.accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  title: Text(
                    '${surahNameFromNumber(v.$1, widget.here.mushaf)} · $ref',
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove $ref from list',
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 21,
                    ),
                    onPressed: _busy
                        ? null
                        : () => _update(_list.toggle(stop), removed: index),
                  ),
                  onTap: () => Navigator.pop(context, stop),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
