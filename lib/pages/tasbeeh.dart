import 'dart:async';
import 'package:flutter/material.dart';
import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../components/tasbeeh_counter.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/tasbeeh_store.dart';

class TasbeehPage extends StatefulWidget {
  const TasbeehPage({super.key, this.store});
  final TasbeehStore? store;
  @override
  State<TasbeehPage> createState() => _TasbeehPageState();
}

class _TasbeehPageState extends State<TasbeehPage> with WidgetsBindingObserver {
  late final TasbeehStore _store = widget.store ?? TasbeehStore.instance;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_store.restore());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_store.flush());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_store.flush());
    super.dispose();
  }

  void _count() => _store.increment();

  Future<void> _confirm(Dhikr dhikr, {bool deleting = false}) async {
    final count = _store.countFor(dhikr.id);
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(deleting ? 'Delete custom dhikr?' : 'Reset this count?'),
        content: Text(
          deleting
              ? 'This removes ${dhikr.label} and its saved count of $count.'
              : 'Reset ${dhikr.label} from $count to zero? Your other counts will stay the same.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(deleting ? 'Delete' : 'Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (deleting) {
      _store.removeCustom(dhikr.id);
    } else if (_store.selected.id == dhikr.id) {
      _store.reset();
    }
  }

  Future<void> _edit([Dhikr? dhikr]) async {
    final result = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (_) => _DhikrEditor(initial: dhikr?.label),
    );
    if (result == null || !mounted) return;
    if (dhikr == null) {
      _store.addCustom(result);
    } else {
      _store.renameCustom(dhikr.id, result);
    }
  }

  Future<void> _sheet({required bool manage}) {
    final palette = AppPalette.of(context);
    return showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.style(context),
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: palette.surface,
      builder: (ctx) => SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: _store,
          builder: (ctx, _) {
            final items = _store.dhikrs
                .where((d) => !manage || d.custom)
                .toList();
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          manage ? 'Custom dhikr' : 'Choose your dhikr',
                          style: TextStyle(
                            color: palette.surfaceText,
                            fontWeight: FontWeight.w600,
                            fontSize: 21,
                            letterSpacing: -.5,
                          ),
                        ),
                      ),
                      const CloseButton(),
                    ],
                  ),
                  if (manage && items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 6, 8, 14),
                      child: Text(
                        'Add a phrase in any language. Each dhikr keeps its own count on this device.',
                        style: TextStyle(height: 1.45),
                      ),
                    ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, box) {
                      final two =
                          box.maxWidth >= 550 &&
                          MediaQuery.textScalerOf(context).scale(16) < 21;
                      final width = two
                          ? (box.maxWidth - 10) / 2
                          : box.maxWidth;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          for (final d in items)
                            SizedBox(
                              width: width,
                              child: manage
                                  ? _customRow(palette, d)
                                  : _choice(ctx, palette, d),
                            ),
                          SizedBox(
                            width: width,
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                              leading: Icon(
                                Icons.add_rounded,
                                color: palette.accent,
                              ),
                              title: Text(
                                manage ? 'Add custom dhikr' : 'Custom dhikr',
                                style: TextStyle(
                                  color: palette.accent,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                              onTap: () {
                                if (!manage) Navigator.pop(ctx);
                                _edit();
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _customRow(AppPalette p, Dhikr d) {
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Rename ${d.label}',
          icon: const Icon(Icons.edit_outlined, size: 21),
          onPressed: () => _edit(d),
        ),
        IconButton(
          tooltip: 'Delete ${d.label}',
          icon: const Icon(Icons.delete_outline, size: 21),
          onPressed: () => _confirm(d, deleting: true),
        ),
      ],
    );
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    final count = Text('Count · ${_store.countFor(d.id)}');
    return Material(
      color: p.surfaceRaised,
      borderRadius: BorderRadius.circular(18),
      child: ListTile(
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        title: Text(
          d.label,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            fontFamilyFallback: ['NotoNaskh'],
          ),
        ),
        subtitle: large
            ? Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [count, actions],
              )
            : count,
        trailing: large ? null : actions,
      ),
    );
  }

  Widget _choice(BuildContext ctx, AppPalette p, Dhikr d) {
    final selected = _store.selected.id == d.id;
    const emerald = Color(0xff19473e);
    final ink = selected ? const Color(0xfffffbf2) : p.surfaceText;
    final accent = selected ? const Color(0xffefd39e) : p.accent;
    final count = _store.countFor(d.id);
    return Material(
      color: selected ? emerald : p.surfaceRaised,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        selected: selected,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
        title: Row(
          children: [
            Expanded(
              child: Text(
                d.label,
                style: TextStyle(
                  color: ink,
                  fontFamilyFallback: ['NotoNaskh'],
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
            if (selected)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(Icons.check_rounded, size: 20, color: accent),
              ),
            if (count > BigInt.zero) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 85),
                child: Text(
                  '$count',
                  semanticsLabel: 'Count $count',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: d.custom
            ? null
            : Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Text(
                    d.meaning,
                    style: TextStyle(
                      fontSize: 13,
                      color: ink.withValues(alpha: .82),
                    ),
                  ),
                  Text(
                    d.arabic,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'NotoNaskh',
                      fontSize: 22,
                      color: ink,
                    ),
                  ),
                ],
              ),
        onTap: () {
          _store.select(d.id);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: _count,
    child: AdaptiveSurface(child: Builder(builder: _buildScaffold)),
  );

  Widget _restoreStatus(AppPalette p) {
    final error = _store.saveError;
    if (error == null) return const Center(child: CircularProgressIndicator());
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: GlassPanel(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline_rounded, color: p.accent, size: 28),
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.text, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                    onPressed: _store.restore,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final p = AppPalette.of(context);
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          context,
          'Tasbeeh',
          actions: [
            IconButton(
              tooltip: 'Manage dhikr',
              onPressed: _store.ready ? () => _sheet(manage: true) : null,
              icon: const Icon(Icons.edit_note_rounded),
            ),
          ],
        ),
        body: !_store.ready
            ? _restoreStatus(p)
            : LayoutBuilder(
                builder: (context, box) {
                  final wide =
                      box.maxWidth >= 530 && box.maxWidth > box.maxHeight;
                  final compact = box.maxHeight < 620 && !wide;
                  final width =
                      ((box.maxHeight -
                                  (wide
                                      ? 18
                                      : compact
                                      ? 214
                                      : 270)) *
                              340 /
                              460)
                          .clamp(wide ? 180.0 : 228.0, 360.0)
                          .clamp(
                            0.0,
                            (wide ? box.maxWidth / 2 : box.maxWidth) - 36,
                          );
                  final device = SizedBox(
                    width: width,
                    child: TasbeehCounter(
                      value: _store.display,
                      onCount: _count,
                      onUndo: _store.undo,
                      onReset: () => _confirm(_store.selected),
                    ),
                  );
                  final d = _store.selected;
                  final phrase = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          backgroundColor: p.surfaceRaised,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                        ),
                        onPressed: () => _sheet(manage: false),
                        iconAlignment: IconAlignment.end,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                        ),
                        label: Text(
                          d.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.surfaceText,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            fontFamilyFallback: const ['NotoNaskh'],
                          ),
                        ),
                      ),
                      if (!d.custom) ...[
                        SizedBox(height: compact ? 6 : 16),
                        Text(
                          d.arabic,
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.isDark
                                ? p.accent
                                : const Color(0xff19473e),
                            fontFamily: 'NotoNaskh',
                            fontSize: compact ? 34 : 42,
                            height: 1.45,
                          ),
                        ),
                        Text(
                          d.meaning,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.text,
                            fontSize: 15,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  );
                  final hint = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Tap anywhere to count',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.text.withValues(alpha: .78),
                          fontSize: 14,
                        ),
                      ),
                      if (_store.saveError != null)
                        TextButton(
                          onPressed: _store.flush,
                          child: Text(_store.saveError!),
                        ),
                    ],
                  );
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: box.maxHeight,
                        minWidth: (box.maxWidth - 32).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                      child: wide
                          ? Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      phrase,
                                      const SizedBox(height: 22),
                                      hint,
                                    ],
                                  ),
                                ),
                                Expanded(child: Center(child: device)),
                              ],
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(height: 8),
                                phrase,
                                SizedBox(height: compact ? 10 : 26),
                                device,
                                SizedBox(height: compact ? 16 : 28),
                                hint,
                                const SizedBox(height: 20),
                              ],
                            ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _DhikrEditor extends StatefulWidget {
  const _DhikrEditor({this.initial});
  final String? initial;

  @override
  State<_DhikrEditor> createState() => _DhikrEditorState();
}

class _DhikrEditorState extends State<_DhikrEditor> {
  late final TextEditingController input = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void save() {
    final label = input.text.trim();
    if (label.isNotEmpty) Navigator.pop(context, label);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.initial == null ? 'Custom dhikr' : 'Rename dhikr'),
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    content: SizedBox(
      width: 320,
      child: TextField(
        controller: input,
        autofocus: true,
        maxLength: 80,
        maxLines: 2,
        minLines: 1,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => save(),
        style: const TextStyle(fontFamilyFallback: ['NotoNaskh']),
        decoration: const InputDecoration(labelText: 'Dhikr name'),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      ValueListenableBuilder(
        valueListenable: input,
        builder: (context, value, _) => FilledButton(
          onPressed: value.text.trim().isEmpty ? null : save,
          child: const Text('Save'),
        ),
      ),
    ],
  );
}
