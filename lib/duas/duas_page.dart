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

  Future<void> _open(QuranDua dua, String citation) async {
    final read = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DuaReading(
          dua: dua,
          citation: citation,
          favourite: _heart(dua),
          source: _source,
          onSourceChanged: (source) => _source = source,
        ),
      ),
    );
    if (mounted && read == true) {
      Navigator.pop(context, (dua.surah, dua.first));
    }
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 680,
    child: Builder(
      builder: (context) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, 'Quranic duas'),
        body: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  _filter(context, 'All'),
                  _filter(context, 'Favourites', favourites: true),
                  for (final topic in DuaTopic.values)
                    _filter(context, topic.label, topic: topic),
                ],
              ),
            ),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: _favourites,
                builder: (context, favourites, _) {
                  final groups = {
                    for (final topic in DuaTopic.values)
                      if (_topic == null || _topic == topic)
                        topic: [
                          for (final dua in topic.duas)
                            if (!_onlyFavourites || favourites.contains(dua.id))
                              dua,
                        ],
                  };
                  return ListView(
                    key: ValueKey((_topic, _onlyFavourites)),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                    children: [
                      if (_onlyFavourites && favourites.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 40,
                            horizontal: 12,
                          ),
                          child: Column(
                            children: [
                              const GlassIcon(
                                Icons.favorite_border_rounded,
                                size: 58,
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Tap the heart beside a dua to keep it here.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: () =>
                                    setState(() => _onlyFavourites = false),
                                child: const Text('Browse all duas'),
                              ),
                            ],
                          ),
                        ),
                      for (final group in groups.entries)
                        if (group.value.isNotEmpty)
                          _group(context, group.key, group.value),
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

  Widget _filter(
    BuildContext context,
    String label, {
    DuaTopic? topic,
    bool favourites = false,
  }) {
    final palette = AppPalette.of(context);
    final active = _topic == topic && _onlyFavourites == favourites;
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
              _topic = topic;
              _onlyFavourites = favourites;
            });
            Scrollable.ensureVisible(
              chip,
              duration: AppMotion.duration(context, false),
              alignment: .5,
            );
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
    final name = surahNameFromNumber(dua.surah, widget.mushaf);
    final citation = '$name · ${dua.reference}';
    return Row(
      children: [
        const SizedBox(width: 4),
        _heart(dua),
        Expanded(
          child: InkWell(
            onTap: () => _open(dua, citation),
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
