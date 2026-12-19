import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/preference_write.dart';
import '../utils/surah_mapper.dart';
import 'dua_reading.dart';
import 'quran_duas.dart';

/// Returns the first ayah of a passage when the reader requests its context.
class DuasPage extends StatefulWidget {
  const DuasPage({super.key, required this.mushaf});

  final String mushaf;

  @override
  State<DuasPage> createState() => _DuasPageState();
}

class _DuasPageState extends State<DuasPage> {
  final _favourites = ValueNotifier(<String>{});
  final _saving = <String>{};
  SharedPreferences? _prefs;
  DuaTopic? _topic;
  bool _onlyFavourites = false;
  String? _source;

  static String _key(String id) => 'quran_duas.favourite.$id';

  @override
  void initState() {
    super.initState();
    _restoreFavourites();
  }

  Future<void> _restoreFavourites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final restored = {
        for (final topic in DuaTopic.values)
          for (final dua in topic.duas)
            if (prefs.getBool(_key(dua.id)) == true) dua.id,
      };
      if (!mounted) return;
      _prefs = prefs;
      _favourites.value = restored;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dua favourites are unavailable.')),
        );
      }
    }
  }

  @override
  void dispose() {
    _favourites.dispose();
    super.dispose();
  }

  Future<void> _toggle(String id) async {
    final prefs = _prefs;
    if (prefs == null || !_saving.add(id)) return;
    final add = !_favourites.value.contains(id);
    try {
      final saved = await writePreference(
        prefs,
        () => add ? prefs.setBool(_key(id), true) : prefs.remove(_key(id)),
      );
      if (!mounted) return;
      if (!saved) throw StateError('Favourite write failed');
      final next = {..._favourites.value};
      add ? next.add(id) : next.remove(id);
      _favourites.value = next;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update favourites. Try again.'),
          ),
        );
      }
    } finally {
      _saving.remove(id);
    }
  }

  Widget _heart(QuranDua dua) => ValueListenableBuilder(
    valueListenable: _favourites,
    builder: (context, favourites, _) {
      final saved = favourites.contains(dua.id);
      return IconButton(
        tooltip: saved
            ? 'Remove ${dua.title} from favourites'
            : 'Add ${dua.title} to favourites',
        onPressed: _prefs == null ? null : () => _toggle(dua.id),
        icon: Icon(
          saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: AppPalette.of(context).accent,
          size: 21,
        ),
      );
    },
  );

  String _citation(QuranDua dua) =>
      '${surahNameFromNumber(dua.surah, widget.mushaf)} · ${dua.reference}';

  // Freeze a session's order so removing a favourite never swaps the dua under
  // the reader. A new session always reflects the current collection.
  Future<void> _open(QuranDua dua) async {
    final topic = DuaTopic.values.firstWhere((t) => t.duas.contains(dua));
    final session = _onlyFavourites
        ? [
            for (final t in DuaTopic.values)
              for (final d in t.duas)
                if (_favourites.value.contains(d.id)) d,
          ]
        : topic.duas;
    var index = session.indexOf(dua);
    var showTranslation = true;
    if (index < 0) return;
    final read = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (context, update) {
            final current = session[index];
            return DuaReading(
              key: ValueKey(current.id),
              dua: current,
              citation: _citation(current),
              favourite: _heart(current),
              source: _source,
              showTranslation: showTranslation,
              onVisibilityChanged: (value) => showTranslation = value,
              onSourceChanged: (source) => _source = source,
              collection: _onlyFavourites ? 'Favourites' : topic.label,
              sequence: '${index + 1} of ${session.length}',
              previous: index > 0 ? () => update(() => index--) : null,
              next: index < session.length - 1
                  ? () => update(() => index++)
                  : null,
            );
          },
        ),
      ),
    );
    if (mounted && read == true) {
      final current = session[index];
      Navigator.pop(context, (current.surah, current.first));
    }
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 960,
    child: Builder(
      builder: (context) {
        final wide =
            MediaQuery.sizeOf(context).width >= 640 &&
            MediaQuery.textScalerOf(context).scale(14) <= 22;
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(context, 'Quranic duas'),
          body: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 36,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 0, 18),
                        primary: false,
                        child: GlassPanel(
                          child: ValueListenableBuilder(
                            valueListenable: _favourites,
                            builder: (context, favourites, _) => Column(
                              children: [
                                _category(
                                  context,
                                  'All',
                                  Icons.apps_rounded,
                                  DuaTopic.values.fold<int>(
                                    0,
                                    (total, t) => total + t.duas.length,
                                  ),
                                ),
                                _category(
                                  context,
                                  'Favourites',
                                  Icons.favorite_border_rounded,
                                  favourites.length,
                                  favourites: true,
                                ),
                                const Divider(indent: 14, endIndent: 14),
                                for (final topic in DuaTopic.values)
                                  _category(
                                    context,
                                    topic.label,
                                    _icon(topic),
                                    topic.duas.length,
                                    topic: topic,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(flex: 64, child: _list()),
                  ],
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Wrap(
                        spacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _filter(context, 'All'),
                          _filter(context, 'Favourites', favourites: true),
                          TextButton.icon(
                            icon: const Icon(Icons.grid_view_rounded, size: 18),
                            onPressed: _chooseTopic,
                            label: Text(_topic?.label ?? 'Topics'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: _list()),
                  ],
                ),
        );
      },
    ),
  );

  Future<void> _chooseTopic() async {
    final topic = await showModalBottomSheet<DuaTopic>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: AppMotion.style(context),
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              const Text(
                'Browse by topic',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              GlassPanel(
                child: Column(
                  children: [
                    for (final t in DuaTopic.values)
                      ListTile(
                        leading: Icon(_icon(t)),
                        title: Text(t.label),
                        selected: t == _topic,
                        trailing: Text('${t.duas.length} duas'),
                        onTap: () => Navigator.pop(context, t),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && topic != null) {
      setState(() {
        _onlyFavourites = false;
        _topic = topic;
      });
    }
  }

  IconData _icon(DuaTopic topic) => switch (topic) {
    DuaTopic.guidance => Icons.explore_outlined,
    DuaTopic.ease => Icons.spa_outlined,
    DuaTopic.family => Icons.people_outline_rounded,
    DuaTopic.forgiveness => Icons.wb_twilight_rounded,
    DuaTopic.protection => Icons.shield_outlined,
    DuaTopic.goodness => Icons.volunteer_activism_outlined,
  };

  Widget _category(
    BuildContext context,
    String label,
    IconData icon,
    int count, {
    DuaTopic? topic,
    bool favourites = false,
  }) {
    final p = AppPalette.of(context);
    final active = _topic == topic && _onlyFavourites == favourites;
    return ListTile(
      selected: active,
      selectedColor: p.onAccent,
      selectedTileColor: p.accent,
      leading: Icon(icon, size: 20),
      minLeadingWidth: 18,
      horizontalTitleGap: 10,
      minTileHeight: 48,
      title: Text(
        label,
        style: TextStyle(
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      trailing: Text('$count'),
      onTap: () => setState(() {
        _topic = topic;
        _onlyFavourites = favourites;
      }),
    );
  }

  Widget _list() => ValueListenableBuilder(
    valueListenable: _favourites,
    builder: (context, favourites, _) {
      final groups = {
        for (final topic in DuaTopic.values)
          if (_topic == null || _topic == topic)
            topic: [
              for (final dua in topic.duas)
                if (!_onlyFavourites || favourites.contains(dua.id)) dua,
            ],
      };
      return ListView(
        key: ValueKey((_topic, _onlyFavourites)),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          if (_onlyFavourites && favourites.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: FilledButton.icon(
                icon: const Icon(Icons.menu_book_rounded),
                label: Text('Read favourites · ${favourites.length}'),
                onPressed: () =>
                    _open(groups.values.expand((duas) => duas).first),
              ),
            ),
          if (_onlyFavourites && favourites.isEmpty)
            GlassPanel(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 28,
                  horizontal: 16,
                ),
                child: Column(
                  children: [
                    const GlassIcon(Icons.favorite_border_rounded, size: 58),
                    const SizedBox(height: 16),
                    const Text(
                      'Your favourite duas',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tap the heart beside a dua to keep it here. Read them together in one sitting.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(() => _onlyFavourites = false),
                      child: const Text('Browse all duas'),
                    ),
                  ],
                ),
              ),
            ),
          for (final group in groups.entries)
            if (group.value.isNotEmpty) _group(context, group.key, group.value),
        ],
      );
    },
  );

  Widget _filter(
    BuildContext context,
    String label, {
    bool favourites = false,
  }) {
    final palette = AppPalette.of(context);
    final active = _topic == null && _onlyFavourites == favourites;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Builder(
        builder: (chip) => ChoiceChip(
          label: Text(label),
          selected: active,
          showCheckmark: false,
          shape: const StadiumBorder(),
          side: BorderSide.none,
          selectedColor: palette.accent,
          backgroundColor: palette.surfaceRaised,
          labelStyle: TextStyle(
            color: active ? palette.onAccent : palette.surfaceText,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
          onSelected: (_) {
            setState(() {
              _topic = null;
              _onlyFavourites = favourites;
            });
          },
        ),
      ),
    );
  }

  Widget _group(BuildContext context, DuaTopic topic, List<QuranDua> duas) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Icon(_icon(topic), color: palette.accent, size: 21),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      topic.label,
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          GlassPanel(
            child: Column(
              children: [
                for (final dua in duas) ...[
                  if (dua != duas.first)
                    const Divider(indent: 55, endIndent: 18),
                  _row(palette, dua),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(AppPalette palette, QuranDua dua) {
    final citation = _citation(dua);
    return Row(
      children: [
        const SizedBox(width: 4),
        _heart(dua),
        Expanded(
          child: InkWell(
            onTap: () => _open(dua),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 15, 12, 15),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dua.title,
                          style: TextStyle(
                            color: palette.text,
                            fontWeight: FontWeight.w600,
                            fontSize: 15.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          citation,
                          style: TextStyle(
                            color: palette.surfaceText.withValues(alpha: .8),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: palette.muted,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
