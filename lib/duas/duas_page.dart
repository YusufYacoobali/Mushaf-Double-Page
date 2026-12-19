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
  // Keep the list position when its parent changes between columns and panes.
  final _listKey = GlobalKey();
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
            if (prefs.get(_key(dua.id)) == true) dua.id,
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
                        child: ValueListenableBuilder(
                          valueListenable: _favourites,
                          builder: (context, favourites, _) =>
                              _categories(context, favourites.length),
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
              Text(
                'Browse by topic',
                style: AppPalette.heading(
                  22,
                  color: AppPalette.of(context).surfaceText,
                ),
              ),
              const SizedBox(height: 16),
              GlassPanel(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final pair =
                        box.maxWidth >= 528 &&
                        MediaQuery.textScalerOf(context).scale(14) < 18;
                    return Wrap(
                      children: [
                        for (final t in DuaTopic.values)
                          SizedBox(
                            width: pair ? box.maxWidth / 2 : box.maxWidth,
                            child: ListTile(
                              leading: Icon(
                                _icon(t),
                                color: AppPalette.of(context).gold,
                              ),
                              minLeadingWidth: 20,
                              horizontalTitleGap: 10,
                              title: Text(
                                t.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              selected: t == _topic,
                              selectedTileColor: AppPalette.of(
                                context,
                              ).accentSoft,
                              trailing: Text(
                                '${t.duas.length} duas',
                                style: TextStyle(
                                  color: AppPalette.of(context).surfaceMuted,
                                  fontSize: 13,
                                ),
                              ),
                              onTap: () => Navigator.pop(context, t),
                            ),
                          ),
                      ],
                    );
                  },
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

  Widget _categories(BuildContext context, int favourites) {
    final p = AppPalette.of(context);
    final grid =
        MediaQuery.sizeOf(context).height < 500 &&
        MediaQuery.sizeOf(context).width >= 720 &&
        MediaQuery.textScalerOf(context).scale(14) <= 16;
    Widget category(
      String label,
      IconData icon,
      int count, {
      DuaTopic? topic,
      bool saved = false,
    }) {
      final active = _topic == topic && _onlyFavourites == saved;
      void select() => setState(() {
        _topic = topic;
        _onlyFavourites = saved;
      });
      final color = active ? p.onAccent : p.surfaceText;
      final title = Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
        ),
      );
      if (!grid) {
        return ListTile(
          selected: active,
          selectedColor: p.onAccent,
          selectedTileColor: p.accent,
          leading: Icon(icon, size: 20),
          minLeadingWidth: 18,
          horizontalTitleGap: 10,
          minTileHeight: 48,
          title: title,
          trailing: Text('$count'),
          onTap: select,
        );
      }
      return Semantics(
        button: true,
        selected: active,
        child: Material(
          color: active ? p.accent : p.surfaceRaised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: active ? p.accent : p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: select,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: active ? color : p.gold, size: 21),
                      if (topic == null) ...[
                        const SizedBox(width: 5),
                        Text('$count', style: TextStyle(color: color)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  title,
                ],
              ),
            ),
          ),
        ),
      );
    }

    final choices = [
      category(
        'All',
        Icons.apps_rounded,
        DuaTopic.values.fold<int>(
          0,
          (total, topic) => total + topic.duas.length,
        ),
      ),
      category(
        'Favourites',
        Icons.favorite_border_rounded,
        favourites,
        saved: true,
      ),
      for (final topic in DuaTopic.values)
        category(topic.label, _icon(topic), topic.duas.length, topic: topic),
    ];
    if (!grid) return GlassPanel(child: Column(children: choices));
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final choice in choices)
            SizedBox(width: (box.maxWidth - 8) / 2, child: choice),
        ],
      ),
    );
  }

  Widget _list() => ValueListenableBuilder(
    key: _listKey,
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
                    Text(
                      'Your favourite duas',
                      style: AppPalette.heading(
                        22,
                        color: AppPalette.of(context).surfaceText,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Save duas with the heart, then read them together in one sitting.',
                      style: TextStyle(fontSize: 15, height: 1.5),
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
          side: BorderSide(color: active ? palette.accent : palette.border),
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
                  Icon(_icon(topic), color: palette.gold, size: 22),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      topic.label,
                      style: AppPalette.heading(20, color: palette.text),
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
                  _row(context, palette, dua),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, AppPalette palette, QuranDua dua) {
    final compact =
        MediaQuery.sizeOf(context).height < 460 ||
        MediaQuery.textScalerOf(context).scale(14) > 19;
    final citation = _citation(dua);
    return Row(
      children: [
        const SizedBox(width: 4),
        _heart(dua),
        Expanded(
          child: InkWell(
            onTap: () => _open(dua),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                4,
                compact ? 10 : 15,
                12,
                compact ? 10 : 15,
              ),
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
                            fontSize: 16,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          citation,
                          style: TextStyle(
                            color: palette.surfaceMuted,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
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
